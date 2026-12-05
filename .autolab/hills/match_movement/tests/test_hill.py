"""Checks on the hill itself, run by `hills check`.

These drive the evaluator over the committed baseline aggregate (no live Godot
run, so the check is fast) and prove a broken submission is rejected.
"""

import importlib.util
from pathlib import Path

from hills import run_evaluator

HILL = Path(__file__).resolve().parents[1]
EXAMPLES = HILL / "examples"


def _module():
    spec = importlib.util.spec_from_file_location("hill_eval", HILL / "eval.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_baseline_scores():
    result = run_evaluator(HILL, EXAMPLES / "baseline")
    assert result["passed"], result["details"]
    assert result["metrics"][0]["name"] == "score"


def test_missing_solution_is_rejected(tmp_path):
    result = run_evaluator(HILL, tmp_path)
    assert not result["passed"]
    assert "solution.json" in result["details"]["error"]


def test_out_of_band_submission_fails(tmp_path):
    module = _module()
    bad = tmp_path / "metrics.json"
    bad.write_text(
        '{"hard_ok": true, "coupling_ok": 0.4, "rest_defence_share": 0.9,'
        ' "offsides_per_game": 3.0, "width_oop_avg": 55.0, "block_len_avg": 28.0,'
        ' "runs_per_10min": 12.0, "active_runner_share": 0.5, "run_to_pass": 0.3,'
        ' "end_stamina_avg": 0.8}'
    )
    solution = tmp_path / "solution.json"
    solution.write_text('{"metrics": "metrics.json"}')
    result = module.eval(tmp_path, metrics=str(bad))
    assert not result["passed"]
    assert result["details"]["failures"]
