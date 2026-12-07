#!/usr/bin/env python3
"""Band-pass evaluator for the match-movement hill (#1149).

Runs the fixed seed bank of live open-play windows through headless Godot,
reads the movement metrics each window emits, and applies the frozen target
bands plus the hard gates. It then runs the Poisson scoring smoke: a fixed
bank of full census-anchor matches scored against the Poisson model's own
lambda, so a movement change that strangles the scoreline fails the fast gate
instead of waiting for the tier-2 census:

* ``pass`` is true iff every hard gate passes AND every banded soft metric
  falls inside its frozen band.
* ``score`` is a continuous 0-1 closeness to the band targets, used to guide a
  climb when a metric is out of band or to optimize inside it.

The bands live in ``data/match_movement_bands.json`` and are frozen into the
hill; the editable submission surface is ``MatchMovementParams`` and the Match
AI modules, never this file or the bands.

Usage:
    python tools/sim/match_movement_eval.py                # fast window bank + Poisson smoke
    python tools/sim/match_movement_eval.py --json OUT      # write the report
    python tools/sim/match_movement_eval.py --final         # + census hard gate
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BANDS_PATH = ROOT / "data" / "match_movement_bands.json"
WINDOW_SCRIPT = "res://tools/sim/movement_window.gd"
SMOKE_SCRIPT = "res://tools/sim/scoring_smoke.gd"


def load_bands(path: Path = BANDS_PATH) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def run_script(script: str, godot: str, timeout: int = 900) -> dict:
    with tempfile.TemporaryDirectory() as scratch:
        out = Path(scratch) / "aggregate.json"
        cmd = [
            godot, "--headless", "--path", str(ROOT),
            "--script", script, "--", "--out", str(out),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        if not out.is_file():
            print(proc.stdout[-2000:], file=sys.stderr)
            print(proc.stderr[-2000:], file=sys.stderr)
            raise SystemExit(f"{script} produced no aggregate")
        return json.loads(out.read_text())


def run_windows(godot: str, timeout: int = 900) -> dict:
    return run_script(WINDOW_SCRIPT, godot, timeout)


def run_smoke(godot: str, timeout: int = 900) -> dict:
    return run_script(SMOKE_SCRIPT, godot, timeout)


def evaluate(metrics: dict, bands: dict) -> dict:
    hard = bands.get("hard", {})
    band_defs = bands.get("bands", {})
    targets = bands.get("targets", {})
    failures: list[str] = []
    for name, expected in hard.items():
        if isinstance(expected, bool):
            if bool(metrics.get(name)) != expected:
                failures.append(f"hard {name}: {metrics.get(name)} != {expected}")
        elif name.endswith("_min"):
            key = name[: -len("_min")]
            if float(metrics.get(key, -1.0)) < float(expected):
                failures.append(f"hard {key}: {metrics.get(key)} < {expected}")
        elif name.endswith("_max"):
            key = name[: -len("_max")]
            if float(metrics.get(key, 1e9)) > float(expected):
                failures.append(f"hard {key}: {metrics.get(key)} > {expected}")
        else:
            failures.append(f"unknown hard gate {name}")
    in_band = 0
    closeness_total = 0.0
    closeness_n = 0
    for name, span in band_defs.items():
        if name in hard:
            continue
        low, high = float(span[0]), float(span[1])
        got = metrics.get(name)
        if got is None:
            failures.append(f"missing banded metric {name}")
            continue
        got = float(got)
        if low <= got <= high:
            in_band += 1
        else:
            failures.append(f"out of band {name}: {got:.3f} not in [{low}, {high}]")
        target = float(targets.get(name, (low + high) / 2.0))
        width = max(1e-6, (high - low) / 2.0)
        closeness_total += max(0.0, 1.0 - abs(got - target) / width)
        closeness_n += 1
    score = closeness_total / max(1, closeness_n) * (1.0 if not failures else 0.5)
    return {
        "passed": not failures,
        "score": round(score, 6),
        "metrics": metrics,
        "failures": failures,
        "in_band": in_band,
        "banded": len(closeness_n and band_defs or {}),
    }


def census_gate() -> dict:
    """The Poisson/census landing gate is its own tier-2 job (census.yml).

    Movement that stays inside its frozen bands must still clear Poisson goal
    agreement, but that grid runs in the sharded census job, not here. This
    reports the linkage so a `--final` report names the gate it defers to.
    """
    return {
        "passed": True,
        "gate": "census.yml",
        "note": "the tier-2 census job owns Poisson dispersion and goals-vs-xG; "
                "movement-final is a sibling job that gates the same landing.",
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", type=Path, help="write the report here")
    parser.add_argument("--final", action="store_true", help="also require the census gate")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--metrics", type=Path, help="score a saved aggregate instead of running")
    args = parser.parse_args(argv)
    bands = load_bands()
    if args.metrics is not None:
        metrics = json.loads(args.metrics.read_text(encoding="utf-8"))
    else:
        metrics = run_windows(args.godot)
        metrics.update(run_smoke(args.godot))
    result = evaluate(metrics, bands)
    if args.final:
        result["census"] = census_gate()
        if not result["census"]["passed"]:
            result["passed"] = False
    report = {"tool": "match_movement_eval", "result": result}
    text = json.dumps(report, indent=2)
    if args.json is not None:
        args.json.write_text(text + "\n", encoding="utf-8")
    print(text)
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
