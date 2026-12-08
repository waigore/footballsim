"""Evaluator for match_movement (#1149).

The frozen eval space is this file plus ``data/match_movement_bands.json`` and
``tools/sim/match_movement_eval.py``: they own the scoring and the real-world target
bands. The editable submission space is ``MatchMovementParams`` and the Match AI
shape/attack/defence/runs modules in the game repo. A climbing submission may not
edit this file, the bands, or the window harness.

The band-pass rule: a report passes iff every hard gate passes and every banded
soft metric falls inside its frozen band. Movement that passes is acceptable in
CI even without maximizing ``score``; a climb is only needed when a metric falls
outside its band (or to optimize inside it).
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

HILL = Path(__file__).resolve().parent
REPO = Path(__file__).resolve().parents[3]
EVAL = REPO / "tools" / "sim" / "match_movement_eval.py"
GODOT = shutil.which("godot") or shutil.which("godot4") or "godot"


def _reject(message: str) -> dict:
    return {"passed": False, "metrics": [], "config": [],
            "details": {"error": message}}


def eval(submission: Path, *, final: bool = False, godot: str = GODOT,
         metrics: str = "") -> dict:
    submission = Path(submission).resolve()
    solution_path = submission / "solution.json"
    if not solution_path.is_file():
        return _reject("submission must contain solution.json")
    try:
        solution = json.loads(solution_path.read_text())
    except json.JSONDecodeError as error:
        return _reject(f"solution.json is not valid JSON: {error}")

    cmd = [sys.executable, str(EVAL), "--godot", godot,
           "--json", str(submission / "report.json")]
    if final:
        cmd.append("--final")
    saved = solution.get("metrics")
    if isinstance(saved, str) and saved:
        path = Path(saved)
        if not path.is_absolute():
            path = (submission / path).resolve()
        cmd.extend(["--metrics", str(path)])
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=1200)
    report_path = submission / "report.json"
    if not report_path.is_file():
        return _reject(f"evaluator produced no report: {proc.stderr[-800:]}")
    report = json.loads(report_path.read_text())
    result = report.get("result", {})
    passed = bool(result.get("passed", False))
    score = float(result.get("score", 0.0))
    return {
        "passed": passed,
        "metrics": [{"name": "score", "value": score, "direction": "max"}],
        "config": [
            {"name": "mode", "value": "test" if final else "validation", "primary": True},
        ],
        "details": {"failures": result.get("failures", []),
                    "in_band": result.get("in_band"), "banded": result.get("banded")},
    }
