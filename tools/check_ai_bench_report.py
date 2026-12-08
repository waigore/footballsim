#!/usr/bin/env python3
"""CI gate: AI-surface PRs must keep match movement inside its frozen bands.

Runs the in-repo ``match_movement`` band-pass evaluator (#1149) when the hill
and its window harness are present. The evaluator's ``pass`` is true iff every
hard gate passes and every banded metric lands inside its frozen target band;
this gate fails the PR when a movement change pushes a metric out of band or
trips a hard gate.

Bootstrap: without the hill, the evaluator or Godot on PATH, exit 0 with a note
so the gate no-ops until that piece exists.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HILL = ROOT / ".autolab" / "hills" / "match_movement"
EVAL = ROOT / "tools" / "sim" / "match_movement_eval.py"
BANDS = ROOT / "data" / "match_movement_bands.json"


def _godot() -> str | None:
    return shutil.which("godot") or shutil.which("godot4")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="origin/main", help="Git base ref (report trail).")
    parser.add_argument("--metrics", type=Path, help="score a saved aggregate instead of a live run.")
    args = parser.parse_args()

    if not HILL.is_dir() or not EVAL.is_file() or not BANDS.is_file():
        print("match_movement hill or evaluator not present — ai-bench-report no-op.")
        return 0

    godot = _godot()
    if godot is None and args.metrics is None:
        print("Godot not on PATH — ai-bench-report no-op until the toolchain is present.")
        return 0

    report_path = Path(tempfile.gettempdir()) / "mm-report.json"
    cmd = [sys.executable, str(EVAL), "--json", str(report_path)]
    if godot is not None:
        cmd.extend(["--godot", godot])
    if args.metrics is not None:
        cmd.extend(["--metrics", str(args.metrics)])

    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=1500)
    if not report_path.is_file():
        print(proc.stdout[-2000:], file=sys.stderr)
        print(proc.stderr[-2000:], file=sys.stderr)
        print("FAIL: the movement evaluator produced no report.", file=sys.stderr)
        return 1

    report = json.loads(report_path.read_text())
    result = report.get("result", {})
    metrics = result.get("metrics", {})
    print("match_movement band-pass:", "PASS" if result.get("passed") else "FAIL")
    print("  score   :", result.get("score"))
    print("  in_band :", result.get("in_band"), "/", result.get("banded"))
    print("  width   :", round(float(metrics.get("width_oop_avg", 0.0)), 1), "m")
    print("  block   :", round(float(metrics.get("block_len_avg", 0.0)), 1), "m")
    print("  runs/10m:", round(float(metrics.get("runs_per_10min", 0.0)), 1))
    print("  goals   :", round(float(metrics.get("goals_per_game", 0.0)), 2),
          "per match (Poisson smoke, lambda/side",
          round(float(metrics.get("poisson_lambda_side", 0.0)), 2), ")")
    print("  xg      :", round(float(metrics.get("xg_per_game", 0.0)), 2), "per match")
    for anchor in ("mci_ips", "mci_mci"):
        if f"{anchor}_lambda_home" not in metrics:
            continue
        print(f"  {anchor}: goals",
              round(float(metrics.get(f"{anchor}_goals_home", 0.0)), 2), "-",
              round(float(metrics.get(f"{anchor}_goals_away", 0.0)), 2),
              "vs lambda",
              round(float(metrics.get(f"{anchor}_lambda_home", 0.0)), 2), "-",
              round(float(metrics.get(f"{anchor}_lambda_away", 0.0)), 2),
              "| gaps",
              round(float(metrics.get(f"{anchor}_gap_home", 0.0)), 2), "/",
              round(float(metrics.get(f"{anchor}_tol_home", 0.0)), 2), ",",
              round(float(metrics.get(f"{anchor}_gap_away", 0.0)), 2), "/",
              round(float(metrics.get(f"{anchor}_tol_away", 0.0)), 2))
    if result.get("passed"):
        print("Movement stays inside its frozen bands and hard gates.")
        return 0
    for failure in result.get("failures", []):
        print(f"FAIL: {failure}", file=sys.stderr)
    print(
        "Movement is out of band or broke a hard gate (including the Poisson "
        "scoring smoke: goals far off the model lambda or off displayed xG). "
        "Run `python tools/sim/match_movement_eval.py`, and, if a band misses, a "
        "hills climb on MatchMovementParams until it is back in band; if the "
        "smoke misses, the scoreline needs the movement/finishing fix, not a "
        "band change.",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
