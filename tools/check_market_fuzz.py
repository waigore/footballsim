#!/usr/bin/env python3
"""Prove the Tier B fuzz gate: determinism, mode parity, replay and the budget.

Runs the market fuzz verb repeatedly and exits 1 on the first failure. The
failure payload is written to .gd-tools/fuzz-ci.json so the sticky tier-2 issue
can name the seed and predicate that broke.

Usage:
    python tools/check_market_fuzz.py
    python tools/check_market_fuzz.py --fail-file .gd-tools/fuzz-ci.json
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERB = ROOT / "tools" / "market_sim.sh"
BASE = ["--seed", "7", "--clubs", "8", "--days", "30", "--deals", "40"]
BUDGET_MS = 120_000


def _run(extra: list[str]) -> tuple[int, dict]:
    command = [str(VERB), "fuzz", *BASE, "--json", *extra]
    process = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    payload: dict = {}
    for line in process.stdout.splitlines():
        text = line.strip()
        if text.startswith("{"):
            try:
                payload = json.loads(text)
            except json.JSONDecodeError:
                continue
    return process.returncode, payload


def _fail(problems: list[str], payload: dict, fail_file: Path | None) -> int:
    for problem in problems:
        print(f"FAIL fuzz: {problem}", file=sys.stderr)
    if fail_file is not None:
        fail_file.parent.mkdir(parents=True, exist_ok=True)
        fail_file.write_text(json.dumps(payload | {"tier": "B", "ok": False}, indent=2),
                             encoding="utf-8")
    return 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fail-file", type=Path, default=None)
    args = parser.parse_args(argv)
    problems: list[str] = []

    code_a, first = _run([])
    code_b, second = _run([])
    if code_a != 0 or code_b != 0:
        problems.append(f"the clean corpus exited {code_a}/{code_b}")
    if first.get("hash") != second.get("hash"):
        problems.append("the same seed produced a different transcript hash")
    if first.get("transcript") != second.get("transcript"):
        problems.append("the same seed produced a different transcript")
    if problems:
        return _fail(problems, first, args.fail_file)

    code_every, every = _run(["--mode", "every_day"])
    code_fixtures, fixtures = _run(["--mode", "fixture_days"])
    if code_every != code_fixtures:
        problems.append("the tick modes disagree on the exit code")
    if bool(every.get("ok")) != bool(fixtures.get("ok")):
        problems.append("the tick modes disagree on the verdict")
    if sorted(every.get("breaches") or []) != sorted(fixtures.get("breaches") or []):
        problems.append("the tick modes disagree on the predicate set")
    if problems:
        return _fail(problems, every, args.fail_file)

    code_plant, planted = _run(["--plant", "signed_after_commit"])
    breach = planted.get("breach") or {}
    if code_plant != 1:
        problems.append(f"the plant exited {code_plant}, not 1")
    if int(breach.get("seed", 0)) != 7:
        problems.append("the plant did not print seed=7")
    if str(breach.get("predicate", "")) != "C-MONEY-02":
        problems.append("the plant did not name C-MONEY-02")
    step = int(breach.get("step", 0))
    if step <= 0:
        problems.append("the plant did not print a step")
    if problems:
        return _fail(problems, planted, args.fail_file)

    code_replay, replay = _run(["--plant", "signed_after_commit", "--stop-at", str(step)])
    if code_replay != 1:
        problems.append(f"--stop-at {step} exited {code_replay}, not 1")
    if int((replay.get("breach") or {}).get("step", -1)) != step:
        problems.append(f"--stop-at {step} did not reproduce the same step")
    if str((replay.get("breach") or {}).get("predicate", "")) != "C-MONEY-02":
        problems.append(f"--stop-at {step} did not reproduce C-MONEY-02")
    code_early, early = _run(["--plant", "signed_after_commit", "--stop-at", str(step - 1)])
    if code_early != 0:
        problems.append(f"--stop-at {step - 1} exited {code_early}, not 0")
    if not bool(early.get("ok")):
        problems.append(f"--stop-at {step - 1} still reported a breach")
    if problems:
        return _fail(problems, replay, args.fail_file)

    code_bench, bench = _run(["--bench"])
    duration = int((bench.get("bench") or {}).get("duration_ms", 0))
    if code_bench != 0:
        problems.append(f"--bench exited {code_bench}, not 0")
    if duration <= 0:
        problems.append("--bench printed no duration")
    if duration > BUDGET_MS:
        problems.append(f"--bench took {duration} ms, over the {BUDGET_MS} ms budget")
    if problems:
        return _fail(problems, bench, args.fail_file)

    if args.fail_file is not None:
        args.fail_file.parent.mkdir(parents=True, exist_ok=True)
        args.fail_file.write_text(json.dumps({"tier": "B", "ok": True}), encoding="utf-8")
    print(f"fuzz: deterministic, modes agree, plant replays at step {step}, "
          f"bench {duration} ms")
    return 0


if __name__ == "__main__":
    sys.exit(main())
