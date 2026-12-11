#!/usr/bin/env python3
"""The one constraints CLI: every landed domain, the cross-domain pass, the fuzz gate.

A domain is config, not a script. `--domain <slug>` dispatches that domain's
checker (bespoke modules for the four custom domains, the shared
`constraints_registry` pass otherwise). `--all` is the cross-domain pass and
`--fuzz` is the Tier B determinism/replay gate. The per-domain flags
(`--check`, `--plants`, `--alloy`, `--oracle`, `--page`, `--print-summary`,
`--prove`, `--self-test`) flow straight through to the domain checker.

Usage:
    python tools/constraints/check.py --domain lineup --check --print-summary
    python tools/constraints/check.py --domain league-setup --prove
    python tools/constraints/check.py --all --check [--strict]
    python tools/constraints/check.py --fuzz --fail-file .gd-tools/fuzz-ci.json
    python tools/constraints/check.py --self-test
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
import time
from pathlib import Path

_HERE = Path(__file__).resolve().parent
for _dir in (_HERE, _HERE / "constraints"):
    if (_dir / "constraints_registry.py").is_file():
        sys.path.insert(0, str(_dir))
        break

import constraints_registry as registry  # noqa: E402

ROOT = registry.ROOT
PYTHON = sys.executable

FUZZ_VERB = ROOT / "tools" / "market_sim" / "run.sh"
FUZZ_BASE = ["--seed", "7", "--clubs", "8", "--days", "30", "--deals", "40"]
FUZZ_BUDGET_MS = 120_000


def _write_world(root: Path, domains: list[str], facts: list[dict],
                 registries: dict[str, list[dict]], pages: dict[str, list[str]]) -> None:
    data = root / "data"
    data.mkdir(parents=True, exist_ok=True)
    (data / "constraint_ownership.json").write_text(
        json.dumps({"version": 1, "domains": domains, "facts": facts}), encoding="utf-8")
    for domain, entries in registries.items():
        paths = registry.domain_paths(domain, root)
        paths["registry"].write_text(json.dumps({"version": 1, "predicates": entries}),
                                     encoding="utf-8")
        ids = pages.get(domain, [str(entry.get("id", "")) for entry in entries])
        paths["page"].write_text("".join(f"| {raw_id} | x | A |\n" for raw_id in ids),
                                 encoding="utf-8")


def _cross_fixture() -> dict:
    return {
        "domains": ["lineup", "fixtures"],
        "facts": [
            {"id": "C-LINEUP-01", "owner": "lineup", "cited_by": []},
            {"id": "C-FIX-01", "owner": "fixtures", "cited_by": ["lineup"]},
        ],
        "registries": {
            "lineup": [{"id": "C-LINEUP-01", "text": "the XI is eligible",
                        "tiers": ["A"], "cites": ["C-FIX-01"]}],
            "fixtures": [{"id": "C-FIX-01", "text": "a fixture key is unique",
                          "tiers": ["A"]}],
        },
        "pages": {},
    }


def _cross_run(world: dict, strict: bool = False) -> list[str]:
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        _write_world(root, world["domains"], world["facts"], world["registries"],
                     world.get("pages", {}))
        problems, _, _ = registry.check_cross_domain(
            json.loads((root / "data" / "constraint_ownership.json").read_text()),
            strict, root)
        return problems


def cross_self_test() -> int:
    problems: list[str] = []
    clean = _cross_fixture()
    if _cross_run(clean):
        problems.extend(f"self-test: the clean two-registry fixture flagged: {p}"
                        for p in _cross_run(clean))

    absent = _cross_fixture()
    absent["registries"]["lineup"][0]["cites"] = ["C-GHOST-01"]
    if not any("C-GHOST-01" in p for p in _cross_run(absent)):
        problems.append("self-test: a cite absent from the map was not caught")

    deferred = _cross_fixture()
    deferred["registries"]["fixtures"][0].update(
        {"tiers": [], "deferred": {"reason": "later", "unblocked_by": 674}})
    if not any("C-FIX-01" in p for p in _cross_run(deferred)):
        problems.append("self-test: a cite of a deferred owner was not caught")

    mismatch = _cross_fixture()
    mismatch["facts"][1]["owner"] = "lineup"
    if not any("C-FIX-01" in p for p in _cross_run(mismatch)):
        problems.append("self-test: a wrong ownership owner was not caught")

    copied = _cross_fixture()
    copied["registries"]["fixtures"][0]["text"] = "The XI is eligible"
    if not any("same fact text" in p for p in _cross_run(copied)):
        problems.append("self-test: the same fact in two registries was not caught")

    repeated = _cross_fixture()
    repeated["registries"]["fixtures"][0]["id"] = "C-LINEUP-01"
    repeated["facts"].append({"id": "C-LINEUP-01", "owner": "fixtures", "cited_by": []})
    if not any("repeats across" in p for p in _cross_run(repeated)):
        problems.append("self-test: an id repeated across registries was not caught")

    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        (root / "data").mkdir(parents=True)
        (root / "data" / "lineup_constraints.json").write_text("{}", encoding="utf-8")
        if registry.orphan_registries(root):
            problems.append("self-test: a landed registry was flagged orphan")
        (root / "data" / "ghost_constraints.json").write_text("{}", encoding="utf-8")
        if not any("ghost_constraints.json" in p
                   for p in registry.orphan_registries(root)):
            problems.append("self-test: an orphan registry was not caught")

    pending = _cross_fixture()
    pending["domains"] = ["lineup", "fixtures", "availability"]
    pending["facts"].append({"id": "C-AVAIL-01", "owner": "availability", "cited_by": ["lineup"]})
    pending["registries"]["lineup"][0]["cites"] = ["C-AVAIL-01"]
    if _cross_run(pending):
        problems.extend(f"self-test: a pending citation failed the pass: {p}"
                        for p in _cross_run(pending))
    if not _cross_run(pending, strict=True):
        problems.append("self-test: --strict did not fail a pending citation")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: the cross-domain failures were caught, an orphan registry is "
          "flagged, and pending citations pass unless --strict")
    return 0


def cross_bench() -> int:
    start = time.perf_counter()
    ownership = registry.load_ownership()
    problems, pending, counts = registry.check_cross_domain(ownership)
    elapsed_ms = (time.perf_counter() - start) * 1000.0
    hook_start = time.perf_counter()
    for _ in range(1000):
        registry.ownership_index(ownership).get("C-LINEUP-01")
    hook_ms = (time.perf_counter() - hook_start) * 1000.0 / 1000.0
    for problem in problems:
        print(f"FAIL {problem}", file=sys.stderr)
    print(f"cross-domain pass: {elapsed_ms:.1f} ms over {counts['registries']} registries, "
          f"{counts['facts']} facts, {len(pending)} pending")
    print(f"dispatch lookup: {hook_ms:.4f} ms")
    if elapsed_ms > 5000.0:
        print("FAIL the cross-domain pass is over 5 s", file=sys.stderr)
        return 1
    if hook_ms > 2.0:
        print("FAIL the dispatch lookup is over 2 ms", file=sys.stderr)
        return 1
    return 1 if problems else 0


def cross_main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="The cross-domain constraint pass.")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--strict", action="store_true",
                        help="fail on a citation whose owner registry has not landed")
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--bench", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return cross_self_test()
    if args.bench:
        return cross_bench()
    if not args.check:
        parser.print_help()
        return 0
    ownership = registry.load_ownership()
    problems, pending, counts = registry.check_cross_domain(ownership, args.strict)
    problems.extend(registry.commit_lint())
    problems.extend(registry.orphan_registries())
    for raw_id in pending:
        print(f"PENDING {raw_id}: the owner registry has not landed")
    for problem in problems:
        print(f"FAIL {problem}", file=sys.stderr)
    if problems:
        return 1
    print(f"{counts['registries']} registries, {counts['facts']} facts, "
          f"{len(pending)} pending")
    return 0


def _fuzz_run(extra: list[str]) -> tuple[int, dict]:
    command = [str(FUZZ_VERB), "fuzz", *FUZZ_BASE, "--json", *extra]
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


def _fuzz_fail(problems: list[str], payload: dict, fail_file: Path | None) -> int:
    for problem in problems:
        print(f"FAIL fuzz: {problem}", file=sys.stderr)
    if fail_file is not None:
        fail_file.parent.mkdir(parents=True, exist_ok=True)
        fail_file.write_text(json.dumps(payload | {"tier": "B", "ok": False}, indent=2),
                             encoding="utf-8")
    return 1


def fuzz_main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="The Tier B fuzz gate.")
    parser.add_argument("--fail-file", type=Path, default=None)
    args = parser.parse_args(argv)
    problems: list[str] = []

    code_a, first = _fuzz_run([])
    code_b, second = _fuzz_run([])
    if code_a != 0 or code_b != 0:
        problems.append(f"the clean corpus exited {code_a}/{code_b}")
    if first.get("hash") != second.get("hash"):
        problems.append("the same seed produced a different transcript hash")
    if first.get("transcript") != second.get("transcript"):
        problems.append("the same seed produced a different transcript")
    if problems:
        return _fuzz_fail(problems, first, args.fail_file)

    code_plant, planted = _fuzz_run(["--plant", "signed_after_commit"])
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
        return _fuzz_fail(problems, planted, args.fail_file)

    code_replay, replay = _fuzz_run(["--plant", "signed_after_commit", "--stop-at", str(step)])
    if code_replay != 1:
        problems.append(f"--stop-at {step} exited {code_replay}, not 1")
    if int((replay.get("breach") or {}).get("step", -1)) != step:
        problems.append(f"--stop-at {step} did not reproduce the same step")
    if str((replay.get("breach") or {}).get("predicate", "")) != "C-MONEY-02":
        problems.append(f"--stop-at {step} did not reproduce C-MONEY-02")
    code_early, early = _fuzz_run(["--plant", "signed_after_commit", "--stop-at", str(step - 1)])
    if code_early != 0:
        problems.append(f"--stop-at {step - 1} exited {code_early}, not 0")
    if not bool(early.get("ok")):
        problems.append(f"--stop-at {step - 1} still reported a breach")
    if problems:
        return _fuzz_fail(problems, replay, args.fail_file)

    code_bench, bench = _fuzz_run(["--bench"])
    duration = int((bench.get("bench") or {}).get("duration_ms", 0))
    if code_bench != 0:
        problems.append(f"--bench exited {code_bench}, not 0")
    if duration <= 0:
        problems.append("--bench printed no duration")
    if duration > FUZZ_BUDGET_MS:
        problems.append(f"--bench took {duration} ms, over the {FUZZ_BUDGET_MS} ms budget")
    if problems:
        return _fuzz_fail(problems, bench, args.fail_file)

    if args.fail_file is not None:
        args.fail_file.parent.mkdir(parents=True, exist_ok=True)
        args.fail_file.write_text(json.dumps({"tier": "B", "ok": True}), encoding="utf-8")
    print(f"fuzz: deterministic, plant replays at step {step}, "
          f"bench {duration} ms")
    return 0


def self_test() -> int:
    problems: list[str] = []
    if cross_self_test() != 0:
        problems.append("self-test: the cross-domain pass failed its own self-test")
    for domain in sorted(registry.DOMAINS):
        try:
            runner = registry.runner_for(domain)
        except Exception as error:  # noqa: BLE001 - report any import failure
            problems.append(f"{domain}: does not dispatch ({error})")
            continue
        if not callable(runner):
            problems.append(f"{domain}: the runner is not callable")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print(f"self-test: every one of {len(registry.DOMAINS)} domains dispatches to a "
          f"checker and the cross-domain failures are caught")
    return 0


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--domain", default=None, metavar="SLUG",
                       help="run one landed domain's checker; the rest of the flags pass through")
    group.add_argument("--all", action="store_true",
                       help="the cross-domain pass (accepts --check, --strict, --bench, --self-test)")
    group.add_argument("--fuzz", action="store_true",
                       help="the Tier B fuzz gate (accepts --fail-file)")
    args, rest = parser.parse_known_args(argv)
    if args.domain:
        return registry.run_domain(args.domain, rest)
    if args.all:
        return cross_main(rest)
    if args.fuzz:
        return fuzz_main(rest)
    if "--self-test" in rest:
        return self_test()
    parser.print_help()
    return 0


if __name__ == "__main__":
    sys.exit(main())
