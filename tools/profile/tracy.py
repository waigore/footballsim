#!/usr/bin/env python3
"""Turn `tracy-csvexport` tables into the shared `run.json` profiler contract.

The Tracy tier is the deep desktop path: a locally built Godot with
`profiler=tracy` talks to `tracy-capture`, then `tracy-csvexport` prints one row
per named zone. We run it twice, once for inclusive time and once with `-e` for
self time, and merge the two tables by zone.

Frames are not in the CSV, so frame health comes from the game's own
`PERF ... frames=N p50_ms=...` line (captured from its stdout).

    python3 tools/profile/tracy.py --self-csv self.csv --total-csv total.csv \
        --log out/game.log --scenario busy-continue --out out
"""

from __future__ import annotations

import argparse
import csv
import json
import sys
from pathlib import Path

from game_log import frame_health_from, markers_from_lines

NAME, FILE, LINE = "name", "src_file", "src_line"
NS, COUNT = "total_ns", "counts"


def read_zones(path: str, column: str) -> dict[tuple[str, str, str], dict]:
    """One csvexport table -> {zone: {ns, calls}} keyed by name/file/line."""
    zones: dict[tuple[str, str, str], dict] = {}
    with open(path, encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        if not reader.fieldnames or column not in reader.fieldnames:
            raise SystemExit("%s has no %s column (is this tracy-csvexport output?)"
                             % (path, column))
        for row in reader:
            key = (row.get(NAME, ""), row.get(FILE, ""), row.get(LINE, ""))
            if not key[0]:
                continue
            try:
                zones[key] = {"ns": float(row.get(column, 0) or 0),
                              "calls": int(float(row.get(COUNT, 0) or 0))}
            except ValueError:
                continue
    return zones


def label(key: tuple[str, str, str]) -> str:
    name, file, line = key
    if not file:
        return name
    if not line or line == "0":
        return "%s:%s" % (file, name)
    return "%s:%s:%s" % (file, line, name)


def build_run(self_zones: dict, total_zones: dict, markers: list[dict], meta: dict) -> dict:
    totals = []
    for key, zone in self_zones.items():
        inclusive = total_zones.get(key, zone)
        totals.append({
            "name": label(key),
            "call_count": zone["calls"],
            "self_ms": round(zone["ns"] / 1e6, 3),
            "total_ms": round(inclusive["ns"] / 1e6, 3),
        })
    totals.sort(key=lambda row: row["self_ms"], reverse=True)
    run = {"meta": dict(meta), "markers": markers, "frames": [], "totals": totals}
    health = frame_health_from(markers)
    if health:
        run["frame_health"] = health
    return run


def _self_test() -> int:
    import tempfile

    head = "name,src_file,src_line,total_ns,total_perc,counts,mean_ns,min_ns,max_ns,std_ns"
    body = [
        "LeagueSeasonSim.fixture,scripts/league_season_sim.gd,412,91000000,42.1,120,758000,1000,4000000,250000",
        "PLRepository.invalidate,scripts/pl_repository.gd,88,12000000,5.6,40,300000,500,900000,10000",
        "Main::iteration,main/main.cpp,0,216000000,100.0,300,720000,100000,91000000,1",
    ]
    with tempfile.TemporaryDirectory() as tmp:
        self_csv = Path(tmp) / "self.csv"
        total_csv = Path(tmp) / "total.csv"
        self_csv.write_text("\n".join([head] + [
            "LeagueSeasonSim.fixture,scripts/league_season_sim.gd,412,70000000,32.0,120,1,1,1,1",
            "PLRepository.invalidate,scripts/pl_repository.gd,88,4000000,1.8,40,1,1,1,1",
            "Main::iteration,main/main.cpp,0,2000000,0.9,300,1,1,1,1",
        ]), encoding="utf-8")
        total_csv.write_text("\n".join([head] + body), encoding="utf-8")
        self_zones = read_zones(str(self_csv), NS)
        total_zones = read_zones(str(total_csv), NS)

    markers = markers_from_lines([
        "PERF scenario=busy-continue phase=continue edge=end wall_ms=2300",
        "PERF scenario=busy-continue frames=300 p50_ms=7.40 p95_ms=18.00 worst_ms=91.00 over_cap=12 wall_ms=2300.0",
    ])
    run = build_run(self_zones, total_zones, markers,
                    {"scenario": "busy-continue", "platform": "desktop",
                     "backend": "tracy", "mode": "godot"})
    assert run["totals"][0]["name"] == "scripts/league_season_sim.gd:412:LeagueSeasonSim.fixture"
    assert run["totals"][0]["self_ms"] == 70.0, run["totals"]
    assert run["totals"][0]["total_ms"] == 91.0
    assert run["totals"][0]["call_count"] == 120
    assert run["frame_health"]["frames"] == 300 and run["frame_health"]["max_ms"] == 91.0
    assert run["frames"] == []
    no_health = build_run(self_zones, total_zones, [], {"scenario": "live"})
    assert "frame_health" not in no_health
    json.dumps(run)
    print("tracy self-test OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--self-csv", help="tracy-csvexport -e output")
    parser.add_argument("--total-csv", help="tracy-csvexport output (inclusive)")
    parser.add_argument("--log", help="game stdout captured during the run")
    parser.add_argument("--scenario", default="")
    parser.add_argument("--seed", type=int, default=None)
    parser.add_argument("--out", help="directory for run.json")
    args = parser.parse_args(argv)
    if args.self_test:
        return _self_test()
    if not (args.self_csv and args.total_csv):
        parser.error("--self-csv and --total-csv are required unless --self-test is given")
    markers = []
    if args.log and Path(args.log).is_file():
        with open(args.log, encoding="utf-8", errors="replace") as handle:
            markers = markers_from_lines(handle)
    run = build_run(read_zones(args.self_csv, NS), read_zones(args.total_csv, NS),
                    markers, {"scenario": args.scenario, "platform": "desktop",
                              "backend": "tracy", "mode": "godot", "seed": args.seed})
    if args.out:
        out = Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        (out / "run.json").write_text(json.dumps(run, indent=2), encoding="utf-8")
    print("PROFILE backend=tracy functions=%d" % len(run["totals"]), file=sys.stderr)
    return 0 if run["totals"] else 1


if __name__ == "__main__":
    raise SystemExit(main())