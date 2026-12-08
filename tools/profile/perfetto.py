#!/usr/bin/env python3
"""Turn an Android Perfetto trace into the shared `run.json` profiler contract.

Godot's Perfetto templates record two categories:

* `godot` — engine zones plus a `Frame time` counter track (one sample per frame,
  in microseconds).
* `godot_scripting` — GDScript zones tagged with `source file` / `line number`
  args (slow; use it for short attribution windows).

We ask `trace_processor` for one kind-tagged result set (frames, functions,
hitch windows), then build the same run shape `summarize.py` already understands.
The game's own `DEVICE`/`PERF` log lines supply phase markers, wall time and the
device when a trace has no counter track.

    python3 tools/profile/perfetto.py --trace out/trace.pftrace \
        --logcat out/logcat.txt --scenario busy-continue --out out

`--self-test` runs `PERFETTO_SQL` against an in-memory SQLite database with the
same tables, so the query and the converter are checked without a phone.
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

from game_log import device_from, frame_health_from, markers_from_lines

PERFETTO_SQL = """
WITH frames AS (
  SELECT c.ts AS end_ts,
         LAG(c.ts) OVER (ORDER BY c.ts) AS start_ts,
         c.value * COALESCE(t.unit_multiplier, 1) AS frame_ms
  FROM counter c
  JOIN counter_track t ON c.track_id = t.id
  WHERE t.name = 'Frame time' AND c.value > 0
),
windows AS (
  SELECT RANK() OVER (ORDER BY frame_ms DESC) AS rnk, end_ts, start_ts, frame_ms
  FROM frames WHERE start_ts IS NOT NULL
),
sliced AS (
  SELECT s.id, s.name, s.ts, s.dur, s.arg_set_id,
         (SELECT a.display_value FROM args a
           WHERE a.arg_set_id = s.arg_set_id AND a.key = 'source file') AS file,
         (SELECT a.display_value FROM args a
           WHERE a.arg_set_id = s.arg_set_id AND a.key = 'line number') AS line,
         s.dur - COALESCE((SELECT SUM(c.dur) FROM slice c WHERE c.parent_id = s.id), 0) AS self_dur
  FROM slice s
  WHERE s.name IS NOT NULL AND s.dur > 0
),
labelled AS (
  SELECT CASE WHEN file IS NULL THEN name
              WHEN line IS NULL THEN file || ':' || name
              ELSE file || ':' || line || ':' || name END AS label,
         ts, dur, self_dur
  FROM sliced
),
funcs AS (
  SELECT label, COUNT(*) AS calls,
         SUM(self_dur) / 1000000.0 AS self_ms, SUM(dur) / 1000000.0 AS total_ms
  FROM labelled GROUP BY label
),
inside AS (
  SELECT w.rnk, w.frame_ms, l.label, l.self_dur,
         ROW_NUMBER() OVER (PARTITION BY w.rnk ORDER BY l.self_dur DESC) AS pos
  FROM windows w
  JOIN labelled l ON l.ts >= w.start_ts AND l.ts + l.dur <= w.end_ts
  WHERE w.rnk <= 3
)
SELECT 'frame', CAST(end_ts AS TEXT), CAST(frame_ms AS TEXT), CAST(rnk AS TEXT), ''
FROM windows
UNION ALL
SELECT 'func', label, CAST(calls AS TEXT), CAST(self_ms AS TEXT), CAST(total_ms AS TEXT)
FROM funcs
UNION ALL
SELECT 'hitch', CAST(rnk AS TEXT), CAST(frame_ms AS TEXT), label, CAST(self_dur / 1000000.0 AS TEXT)
FROM inside WHERE pos <= 5
"""


def _number(text: str) -> float:
    try:
        return float(text)
    except (TypeError, ValueError):
        return 0.0


def parse_rows(text: str) -> list[dict]:
    """CSV rows from trace_processor, keyed by the SQL's kind-tagged columns."""
    rows = []
    reader = csv.reader(io.StringIO(text))
    header = True
    for raw in reader:
        if not raw or len(raw) < 3:
            continue
        if header and not raw[0] in ("frame", "func", "hitch"):
            header = False
            continue
        header = False
        rows.append({"kind": raw[0], "a": raw[1] if len(raw) > 1 else "",
                     "b": raw[2] if len(raw) > 2 else "",
                     "c": raw[3] if len(raw) > 3 else "",
                     "d": raw[4] if len(raw) > 4 else ""})
    return rows


def build_run(rows: list[dict], markers: list[dict], meta: dict) -> dict:
    """Frames, totals and hitch windows -> the run shape summarize.py consumes."""
    frames = []
    for row in rows:
        if row["kind"] == "frame":
            frames.append({"frame_ms": round(_number(row["b"]), 3),
                           "rank": int(_number(row["c"])), "functions": []})
    hitch_functions: dict[int, list[dict]] = {}
    for row in rows:
        if row["kind"] != "hitch":
            continue
        rank = int(_number(row["a"]))
        hitch_functions.setdefault(rank, []).append({
            "name": row["c"] or "?",
            "self_ms": round(_number(row["d"]), 3),
        })
    for frame in frames:
        frame["functions"] = hitch_functions.get(frame["rank"], [])
    frames.sort(key=lambda f: f["frame_ms"])

    totals = [
        {"name": row["a"], "call_count": int(_number(row["b"])),
         "self_ms": round(_number(row["c"]), 3), "total_ms": round(_number(row["d"]), 3)}
        for row in rows if row["kind"] == "func" and row["a"]
    ]
    meta = dict(meta)
    meta.update({k: v for k, v in device_from(markers).items() if v not in ("", None)})
    run = {"meta": meta, "markers": markers, "frames": frames, "totals": totals}
    health = frame_health_from(markers)
    if health:
        run["frame_health"] = health
    return run


def summarise_trace(processor: str, trace: str, sql: str = PERFETTO_SQL) -> str:
    """Run the query with both the new subcommand CLI and the legacy flat one."""
    name = Path(processor).name
    if "trace_processor_shell" in name:
        command = [processor, "-q", "-", trace]
        stdin = sql
    else:
        command = [processor, "query", "--format", "csv", "-f", "-", trace]
        stdin = sql
    result = subprocess.run(command, input=stdin, capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit("trace_processor failed (%d): %s"
                         % (result.returncode, result.stderr.strip()[-2000:]))
    return result.stdout


def _self_test() -> int:
    import sqlite3

    db = sqlite3.connect(":memory:")
    db.executescript("""
        CREATE TABLE counter_track (id INTEGER PRIMARY KEY, name TEXT, unit TEXT,
                                    unit_multiplier INTEGER);
        CREATE TABLE counter (ts INTEGER, value REAL, track_id INTEGER);
        CREATE TABLE slice (id INTEGER PRIMARY KEY, ts INTEGER, dur INTEGER, name TEXT,
                            depth INTEGER, parent_id INTEGER, track_id INTEGER,
                            arg_set_id INTEGER);
        CREATE TABLE args (arg_set_id INTEGER, key TEXT, display_value TEXT);
        INSERT INTO counter_track VALUES (1, 'Frame time', 'ms', 1000);
        INSERT INTO counter VALUES
            (1000000, 0.008, 1), (91000000, 0.090, 1),
            (103000000, 0.012, 1), (114000000, 0.011, 1);
        INSERT INTO slice VALUES
            (2, 1000000, 6000000, 'res://a.gd', 1, NULL, 1, 10),
            (3, 1100000, 3000000, 'slow_coroutine', 2, 2, 1, 11),
            (4, 1000000, 90000000, 'GodotProfileZone', 0, NULL, 1, NULL),
            (5, 1000000, 85000000, 'res://busy.gd', 1, 4, 1, 20),
            (6, 91000000, 5000000, 'res://a.gd', 1, NULL, 1, 10);
        INSERT INTO args VALUES
            (10, 'source file', 'res://a.gd'), (10, 'line number', '12'),
            (11, 'source file', 'res://a.gd'), (11, 'line number', '40'),
            (20, 'source file', 'res://busy.gd'), (20, 'line number', '7');
    """)
    rows = parse_rows("\n".join(
        ",".join(str(cell) for cell in row) for row in db.execute(PERFETTO_SQL).fetchall()))
    assert {row["kind"] for row in rows} == {"frame", "func", "hitch"}, rows
    markers = markers_from_lines([
        "I godot : DEVICE model=Pixel 8 os=14 renderer=Mali-G715 cpus=9 scenario=live seed=7",
        "I godot : PERF scenario=live phase=create edge=end wall_ms=420",
        "I godot : PROFILE scenario=live done",
    ])
    run = build_run(rows, markers, {"scenario": "live", "platform": "android",
                                    "backend": "perfetto", "mode": "scripting"})
    assert len(run["frames"]) == 3, run["frames"]
    assert run["frames"][-1]["frame_ms"] == 90.0, run["frames"]
    assert run["frames"][-1]["functions"][0]["name"] == "res://busy.gd:7:res://busy.gd"
    assert run["frames"][-1]["functions"][0]["self_ms"] == 85.0
    by_name = {row["name"]: row for row in run["totals"]}
    assert by_name["res://a.gd:40:slow_coroutine"]["self_ms"] == 3.0, by_name
    assert run["meta"]["device"] == "Pixel 8" and run["meta"]["seed"] == 7

    without_health = build_run(rows, [], {"scenario": "live"})
    assert "frame_health" not in without_health
    assert without_health["meta"].get("device", "") == ""
    print("perfetto self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--trace", help=".pftrace file")
    parser.add_argument("--logcat", help="captured logcat text with DEVICE/PERF lines")
    parser.add_argument("--scenario", default="")
    parser.add_argument("--mode", default="godot", choices=("godot", "scripting"))
    parser.add_argument("--seed", type=int, default=None)
    parser.add_argument("--out", help="directory for run.json")
    parser.add_argument("--trace-processor",
                        default=os.environ.get("TRACE_PROCESSOR_BIN", ""),
                        help="trace_processor / trace_processor_shell binary")
    args = parser.parse_args(argv)
    if args.self_test:
        return _self_test()
    if not args.trace:
        parser.error("--trace is required unless --self-test is given")
    processor = args.trace_processor or shutil.which("trace_processor") \
        or shutil.which("trace_processor_shell")
    if not processor:
        raise SystemExit(
            "trace_processor not found. Download it from https://get.perfetto.dev/trace_processor "
            "(chmod +x) and pass --trace-processor, or set TRACE_PROCESSOR_BIN. "
            "The trace is kept at %s." % args.trace)
    markers = []
    if args.logcat and Path(args.logcat).is_file():
        with open(args.logcat, encoding="utf-8", errors="replace") as handle:
            markers = markers_from_lines(handle)
    rows = parse_rows(summarise_trace(processor, args.trace))
    meta = {"scenario": args.scenario, "platform": "android", "backend": "perfetto",
            "mode": args.mode, "seed": args.seed}
    run = build_run(rows, markers, meta)
    if args.out:
        out = Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        (out / "run.json").write_text(json.dumps(run, indent=2), encoding="utf-8")
    print("PROFILE backend=perfetto frames=%d functions=%d" % (
        len(run["frames"]), len(run["totals"])), file=sys.stderr)
    return 0 if run["totals"] or run["frames"] else 1


if __name__ == "__main__":
    raise SystemExit(main())