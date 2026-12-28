#!/usr/bin/env python3
"""Normalise a profile capture into summary.json + Markdown, with before/after diff.

Backends (desktop remote debugger, Android Perfetto, desktop Tracy) all feed the
same run shape, so an agent can compare two runs without knowing the source:

    run = {
        "meta":  {...},
        "markers": [{"scenario": str, "phase": "begin|end", "wall_ms": float}, ...],
        "frames": [{"frame_ms": float, "script_ms": float, "process_ms": float,
                    "physics_ms": float, "servers": {name: ms},
                    "functions": [{"name": str, "call_count": int,
                                   "self_ms": float, "total_ms": float,
                                   "internal_ms": float}]}, ...],
        "totals": [{"name": str, "call_count": int, "self_ms": float,
                    "total_ms": float, "internal_ms": float}, ...],
        "wall_ms": float,
    }

Nothing here talks to Godot: every function is pure and deterministic, so the
self-test can assert the contract without a device or a running game.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

TOP_N = 15
WORST_N = 3
FRAME_BUDGET_MS = 1000.0 / 60.0
HITCH_MS = 50.0

SCENARIO_HINTS = {
    "all-leagues-create": "build/install plus midseason_catchup slices; check worst slice and queries",
    "busy-continue": "Continue is sliced through LeagueBusyJob; a spread frame means steady cost",
    "market-window": "market AI ticks churn deals; non-GDScript time is likely SQLite",
    "match-watch": "watched match ticks the engine and highlights; look at sim functions",
    "goal-clip": "clip build simulates 600 ticks; stalls are the chunk the loader waits on",
    "live": "interactive boot; steady frames with no single hot function is normal",
}


def _pct(values: list[float], q: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    if len(ordered) == 1:
        return ordered[0]
    pos = (len(ordered) - 1) * q
    lo = int(pos)
    hi = min(lo + 1, len(ordered) - 1)
    frac = pos - lo
    return ordered[lo] + (ordered[hi] - ordered[lo]) * frac


def wall_ms(run: dict) -> float:
    if run.get("meta", {}).get("wall_ms"):
        return float(run["meta"]["wall_ms"])
    phases = scenario_phases(run)
    if phases:
        return sum(row["wall_ms"] for row in phases)
    if run.get("wall_ms"):
        return float(run["wall_ms"])
    begin = _marker(run, "begin")
    end = _marker(run, "end")
    if begin is not None and end is not None:
        return max(0.0, end - begin)
    return sum(float(f.get("frame_ms", 0.0)) for f in run.get("frames", []))


def scenario_phases(run: dict) -> list[dict]:
    """The game's own PERF scenario=... phase=... edge=end wall_ms=N lines."""
    rows = []
    for marker in run.get("markers", []):
        if marker.get("tag") != "PERF" or marker.get("edge") != "end":
            continue
        if not isinstance(marker.get("wall_ms"), (int, float)):
            continue
        rows.append({"phase": str(marker.get("phase", "")),
                     "wall_ms": float(marker["wall_ms"]),
                     "detail": {k: v for k, v in marker.items()
                                if k not in ("tag", "phase", "edge", "wall_ms")}})
    return rows


def _marker(run: dict, phase: str) -> float | None:
    for m in run.get("markers", []):
        if m.get("phase") == phase and isinstance(m.get("wall_ms"), (int, float)):
            return float(m.get("wall_ms", 0.0))
    return None


def frame_health(frames: list[dict]) -> dict:
    times = [float(f.get("frame_ms", 0.0)) for f in frames]
    return {
        "frames": len(times),
        "p50_ms": round(_pct(times, 0.50), 3),
        "p95_ms": round(_pct(times, 0.95), 3),
        "p99_ms": round(_pct(times, 0.99), 3),
        "max_ms": round(max(times), 3) if times else 0.0,
        "over_16_6": sum(1 for t in times if t > FRAME_BUDGET_MS),
        "over_50": sum(1 for t in times if t > HITCH_MS),
    }


def normalised_health(run: dict) -> dict:
    """Prefer the run's own health block, e.g. a backend that cannot list frames."""
    given = run.get("frame_health")
    if not isinstance(given, dict) or not given:
        return frame_health(run.get("frames", []))
    base = frame_health([])
    for key in base:
        if key in given and isinstance(given[key], (int, float)):
            base[key] = given[key]
    return base


def _rank_functions(rows: list[dict], key: str, total: float, limit: int = TOP_N) -> list[dict]:
    named = [r for r in rows
             if str(r.get("name", "")).strip()
             and not str(r.get("name", "")).startswith("sig#")]
    ranked = sorted(named, key=lambda r: float(r.get(key, 0.0)), reverse=True)[:limit]
    out = []
    for r in ranked:
        value = float(r.get(key, 0.0))
        out.append({
            "name": str(r.get("name", "?")),
            "value_ms": round(value, 3),
            "share": round(value / total, 4) if total > 0 else 0.0,
            "call_count": int(r.get("call_count", 0)),
        })
    return out


def top_functions(run: dict) -> tuple[list[dict], list[dict]]:
    totals = run.get("totals") or []
    if not totals:
        merged: dict[str, dict] = {}
        for frame in run.get("frames", []):
            for fn in frame.get("functions", []):
                row = merged.setdefault(str(fn.get("name", "?")), {
                    "name": fn.get("name", "?"), "call_count": 0,
                    "self_ms": 0.0, "total_ms": 0.0,
                })
                row["call_count"] += int(fn.get("call_count", 0))
                row["self_ms"] += float(fn.get("self_ms", 0.0))
                row["total_ms"] += float(fn.get("total_ms", 0.0))
        totals = list(merged.values())
    script_time = sum(float(r.get("self_ms", 0.0)) for r in totals)
    by_self = _rank_functions(totals, "self_ms", script_time)
    by_total = _rank_functions(totals, "total_ms", script_time)
    return by_self, by_total


def worst_frames(run: dict) -> list[dict]:
    frames = sorted(run.get("frames", []),
                    key=lambda f: float(f.get("frame_ms", 0.0)), reverse=True)[:WORST_N]
    out = []
    for i, frame in enumerate(frames):
        fns = sorted(frame.get("functions", []),
                     key=lambda r: float(r.get("self_ms", 0.0)), reverse=True)[:5]
        out.append({
            "rank": i + 1,
            "frame_ms": round(float(frame.get("frame_ms", 0.0)), 3),
            "script_ms": round(float(frame.get("script_ms", 0.0)), 3),
            "functions": [{"name": str(r.get("name", "?")),
                           "self_ms": round(float(r.get("self_ms", 0.0)), 3)} for r in fns],
        })
    return out


def diagnostic_hints(run: dict, health: dict) -> list[str]:
    hints: list[str] = []
    scenario = str(run.get("meta", {}).get("scenario", ""))
    if scenario in SCENARIO_HINTS:
        hints.append(SCENARIO_HINTS[scenario])
    total = wall_ms(run)
    script_frames = [f for f in run.get("frames", []) if "script_ms" in f]
    script = sum(float(f.get("script_ms", 0.0)) for f in script_frames)
    if script_frames and total > 0 and script / total >= 0.6:
        hints.append("GDScript dominates (%.0f%% of wall); start from the self-time table"
                     % (100.0 * script / total))
    elif script_frames and total > 0 and script / total <= 0.2:
        hints.append("most wall time is outside GDScript; check SQLite/load/physics waits")
    if health["max_ms"] >= 2.0 * max(health["p50_ms"], 1.0) and health["frames"] > 3:
        hints.append("one frame is %.1fx the p50: a chunking stall, not steady throughput"
                     % (health["max_ms"] / max(health["p50_ms"], 1.0)))
    if health["over_50"]:
        hints.append("%d frame(s) over %.0f ms: raised frame cap or traced scripting overhead"
                     % (health["over_50"], HITCH_MS))
    mode = str(run.get("meta", {}).get("mode", "godot"))
    if mode == "scripting":
        hints.append("godot_scripting tracing adds heavy overhead; use it for attribution only")
    return hints


def build_summary(run: dict) -> dict:
    health = normalised_health(run)
    by_self, by_total = top_functions(run)
    meta = dict(run.get("meta", {}))
    return {
        "run": {
            "platform": meta.get("platform", "desktop"),
            "backend": meta.get("backend", "remote"),
            "scenario": meta.get("scenario", ""),
            "mode": meta.get("mode", "godot"),
            "seed": meta.get("seed"),
            "device": meta.get("device", ""),
            "cpu": meta.get("cpu", ""),
            "renderer": meta.get("renderer", ""),
            "competitions": meta.get("competitions"),
            "fixtures": meta.get("fixtures"),
            "wall_ms": round(wall_ms(run), 3),
        },
        "frame_health": health,
        "phases": scenario_phases(run),
        "top_self": by_self,
        "top_inclusive": by_total,
        "worst_frames": worst_frames(run),
        "hints": diagnostic_hints(run, health),
    }


def compare(base: dict, cur: dict) -> dict:
    b_run, c_run = base.get("run", {}), cur.get("run", {})
    b_health, c_health = base.get("frame_health", {}), cur.get("frame_health", {})
    b_wall = float(b_run.get("wall_ms", 0.0))
    c_wall = float(c_run.get("wall_ms", 0.0))

    def pct(old: float, new: float) -> float | None:
        if old == 0:
            return None
        return round((new - old) / old * 100.0, 2)

    def funcs(summary: dict) -> dict[str, float]:
        return {row["name"]: float(row["value_ms"]) for row in summary.get("top_self", [])}

    b_funcs, c_funcs = funcs(base), funcs(cur)
    per_function = []
    for name in sorted(set(b_funcs) | set(c_funcs)):
        if name.startswith("sig#"):
            continue
        old = b_funcs.get(name, 0.0)
        new = c_funcs.get(name, 0.0)
        if old == 0 and new == 0:
            continue
        per_function.append({
            "name": name,
            "base_ms": round(old, 3),
            "cur_ms": round(new, 3),
            "delta_ms": round(new - old, 3),
            "delta_pct": pct(old, new),
        })
    per_function.sort(key=lambda r: r["delta_ms"], reverse=True)
    return {
        "wall_ms": {"base": round(b_wall, 3), "cur": round(c_wall, 3),
                    "delta_ms": round(c_wall - b_wall, 3), "delta_pct": pct(b_wall, c_wall)},
        "p95_ms": {"base": b_health.get("p95_ms", 0.0), "cur": c_health.get("p95_ms", 0.0),
                   "delta_ms": round(float(c_health.get("p95_ms", 0.0))
                                     - float(b_health.get("p95_ms", 0.0)), 3)},
        "over_50": {"base": b_health.get("over_50", 0), "cur": c_health.get("over_50", 0)},
        "functions": per_function[:TOP_N],
    }


def _table(rows: list[dict], headers: tuple[str, ...], keys: tuple[str, ...]) -> list[str]:
    lines = ["| " + " | ".join(headers) + " |",
             "|" + "|".join("---" for _ in headers) + "|"]
    for row in rows:
        cells = []
        for key in keys:
            value = row.get(key, "")
            cells.append(("%.3f" % value) if isinstance(value, float) else str(value))
        lines.append("| " + " | ".join(cells) + " |")
    return lines


def format_markdown(summary: dict, diff: dict | None = None) -> str:
    run = summary["run"]
    health = summary["frame_health"]
    out = [
        "## Profile — %s" % run.get("scenario", "?"),
        "",
        "platform=%s backend=%s mode=%s wall=%.3fs" % (
            run.get("platform"), run.get("backend"), run.get("mode"),
            float(run.get("wall_ms", 0.0)) / 1000.0),
        "",
        "### Frame health",
        "",
        "| frames | p50 ms | p95 ms | p99 ms | max ms | >16.6 | >50 |",
        "|---|---|---|---|---|---|---|",
        "| %d | %.3f | %.3f | %.3f | %.3f | %d | %d |" % (
            health["frames"], health["p50_ms"], health["p95_ms"], health["p99_ms"],
            health["max_ms"], health["over_16_6"], health["over_50"]),
        "",
    ]
    if summary.get("phases"):
        out += ["### Scenario phases", ""]
        out += _table(summary["phases"], ("phase", "wall ms"), ("phase", "wall_ms"))
        out += [""]
    out += [
        "### Top functions by self time",
        "",
    ]
    out += _table(summary["top_self"], ("function", "self ms", "share", "calls"),
                  ("name", "value_ms", "share", "call_count"))
    out += ["", "### Top functions by inclusive time", ""]
    out += _table(summary["top_inclusive"], ("function", "inclusive ms", "share", "calls"),
                  ("name", "value_ms", "share", "call_count"))
    out += ["", "### Worst frames", ""]
    for frame in summary["worst_frames"]:
        inside = ", ".join("%s (%.2f)" % (f["name"], f["self_ms"]) for f in frame["functions"])
        if "script_ms" in frame:
            out.append("- frame #%d %.1f ms (script %.1f ms): %s" % (
                frame["rank"], frame["frame_ms"], frame["script_ms"], inside or "—"))
        else:
            out.append("- frame #%d %.1f ms: %s" % (
                frame["rank"], frame["frame_ms"], inside or "—"))
    if summary["hints"]:
        out += ["", "### Hints", ""]
        out += ["- " + h for h in summary["hints"]]
    if diff:
        out += ["", "### Before / after", ""]
        wall = diff["wall_ms"]
        wall_pct = "n/a" if wall["delta_pct"] is None else "%+.2f%%" % wall["delta_pct"]
        out.append("- wall %+.3f ms (%s)" % (wall["delta_ms"], wall_pct))
        out.append("- p95 %+.3f ms" % diff["p95_ms"]["delta_ms"])
        out.append("- frames over 50 ms: %d -> %d" % (
            diff["over_50"]["base"], diff["over_50"]["cur"]))
        out += ["", "| function | base ms | cur ms | delta ms | delta % |",
                "|---|---|---|---|---|"]
        for row in diff["functions"]:
            pct = "n/a" if row["delta_pct"] is None else "%+.1f%%" % row["delta_pct"]
            out.append("| %s | %.3f | %.3f | %+.3f | %s |" % (
                row["name"], row["base_ms"], row["cur_ms"], row["delta_ms"], pct))
    return "\n".join(out) + "\n"


def _self_test() -> int:
    run = {
        "meta": {"scenario": "busy-continue", "platform": "desktop", "backend": "remote"},
        "markers": [{"phase": "begin", "wall_ms": 100.0},
                    {"phase": "end", "wall_ms": 350.0}],
        "frames": [
            {"frame_ms": 8.0, "script_ms": 6.0,
             "functions": [{"name": "A.gd:1:f", "call_count": 2, "self_ms": 4.0,
                            "total_ms": 5.0}]},
            {"frame_ms": 70.0, "script_ms": 60.0,
             "functions": [{"name": "B.gd:2:g", "call_count": 3, "self_ms": 55.0,
                            "total_ms": 58.0}]},
        ],
        "totals": [
            {"name": "A.gd:1:f", "call_count": 2, "self_ms": 4.0, "total_ms": 5.0},
            {"name": "B.gd:2:g", "call_count": 3, "self_ms": 55.0, "total_ms": 58.0},
        ],
    }
    summary = build_summary(run)
    assert summary["run"]["wall_ms"] == 250.0, summary["run"]["wall_ms"]
    assert summary["frame_health"]["over_50"] == 1
    assert summary["top_self"][0]["name"] == "B.gd:2:g"
    assert summary["worst_frames"][0]["frame_ms"] == 70.0
    assert 0.0 <= summary["top_self"][0]["share"] <= 1.0

    base = build_summary(run)
    faster = json.loads(json.dumps(run))
    faster["markers"] = [{"phase": "begin", "wall_ms": 100.0},
                         {"phase": "end", "wall_ms": 200.0}]
    faster["totals"][1]["self_ms"] = 20.0
    diff = compare(base, build_summary(faster))
    assert diff["wall_ms"]["delta_ms"] == -150.0, diff["wall_ms"]
    assert diff["wall_ms"]["delta_pct"] == -60.0, diff["wall_ms"]
    assert diff["over_50"]["base"] == 1

    text = format_markdown(summary, diff)
    for needle in ("Frame health", "Top functions", "Before / after", "wall"):
        assert needle in text, needle
    json.dumps(summary)  # must be serialisable

    marked = json.loads(json.dumps(run))
    marked["markers"] = [
        {"tag": "PERF", "phase": "create", "edge": "end", "wall_ms": 300},
        {"tag": "PERF", "phase": "continue", "edge": "end", "wall_ms": 120},
    ]
    phased = build_summary(marked)
    assert phased["run"]["wall_ms"] == 420.0, phased["run"]["wall_ms"]
    assert [row["phase"] for row in phased["phases"]] == ["create", "continue"]
    assert "Scenario phases" in format_markdown(phased)

    native = json.loads(json.dumps(run))
    native.pop("frames")
    native["frame_health"] = {"frames": 400, "p50_ms": 8.0, "p95_ms": 20.0,
                              "p99_ms": 40.0, "max_ms": 90.0, "over_16_6": 30,
                              "over_50": 2}
    native["meta"]["backend"] = "tracy"
    native_health = build_summary(native)["frame_health"]
    assert native_health["frames"] == 400 and native_health["max_ms"] == 90.0
    assert native_health["over_50"] == 2
    assert build_summary(run)["frame_health"]["frames"] == 2
    print("summarize self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--run", help="raw run JSON to summarise")
    parser.add_argument("--out", help="directory to write summary.json + summary.md")
    parser.add_argument("--compare", help="baseline summary.json for a before/after diff")
    args = parser.parse_args(argv)
    if args.self_test:
        return _self_test()
    if not args.run:
        parser.error("--run is required unless --self-test is given")
    run = json.loads(Path(args.run).read_text(encoding="utf-8"))
    summary = build_summary(run)
    diff = None
    if args.compare:
        diff = compare(json.loads(Path(args.compare).read_text(encoding="utf-8")), summary)
    text = format_markdown(summary, diff)
    if args.out:
        out = Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        (out / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
        (out / "summary.md").write_text(text, encoding="utf-8")
        if diff:
            (out / "diff.json").write_text(json.dumps(diff, indent=2), encoding="utf-8")
    sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
