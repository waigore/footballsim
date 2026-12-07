#!/usr/bin/env python3
"""Run the cross-domain constraint pass (#676).

The six new domains and the market registry share one schema. This pass proves
the ownership map holds each fact once, that every landed registry mirrors its
prose page, that no two registries carry the same fact, and that a citation
resolves to the owner's registry (or is reported pending until it lands).

Usage:
    python tools/constraints/check_constraints_all.py --check
    python tools/constraints/check_constraints_all.py --check --strict
    python tools/constraints/check_constraints_all.py --self-test
    python tools/constraints/check_constraints_all.py --bench
"""

from __future__ import annotations

import argparse
import json
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import constraints_registry as registry  # noqa: E402

ROOT = registry.ROOT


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


def _fixture() -> dict:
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


def _run(world: dict, strict: bool = False) -> list[str]:
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        _write_world(root, world["domains"], world["facts"], world["registries"],
                     world.get("pages", {}))
        problems, _, _ = registry.check_cross_domain(
            json.loads((root / "data" / "constraint_ownership.json").read_text()),
            strict, root)
        return problems


def self_test() -> int:
    problems: list[str] = []
    clean = _fixture()
    if _run(clean):
        problems.extend(f"self-test: the clean two-registry fixture flagged: {p}"
                        for p in _run(clean))

    absent = _fixture()
    absent["registries"]["lineup"][0]["cites"] = ["C-GHOST-01"]
    if not any("C-GHOST-01" in p for p in _run(absent)):
        problems.append("self-test: a cite absent from the map was not caught")

    deferred = _fixture()
    deferred["registries"]["fixtures"][0].update(
        {"tiers": [], "deferred": {"reason": "later", "unblocked_by": 674}})
    if not any("C-FIX-01" in p for p in _run(deferred)):
        problems.append("self-test: a cite of a deferred owner was not caught")

    mismatch = _fixture()
    mismatch["facts"][1]["owner"] = "lineup"
    if not any("C-FIX-01" in p for p in _run(mismatch)):
        problems.append("self-test: a wrong ownership owner was not caught")

    copied = _fixture()
    copied["registries"]["fixtures"][0]["text"] = "The XI is eligible"
    if not any("same fact text" in p for p in _run(copied)):
        problems.append("self-test: the same fact in two registries was not caught")

    repeated = _fixture()
    repeated["registries"]["fixtures"][0]["id"] = "C-LINEUP-01"
    repeated["facts"].append({"id": "C-LINEUP-01", "owner": "fixtures", "cited_by": []})
    if not any("repeats across" in p for p in _run(repeated)):
        problems.append("self-test: an id repeated across registries was not caught")

    pending = _fixture()
    pending["domains"] = ["lineup", "fixtures", "availability"]
    pending["facts"].append({"id": "C-AVAIL-01", "owner": "availability", "cited_by": ["lineup"]})
    pending["registries"]["lineup"][0]["cites"] = ["C-AVAIL-01"]
    if _run(pending):
        problems.extend(f"self-test: a pending citation failed the pass: {p}"
                        for p in _run(pending))
    if not _run(pending, strict=True):
        problems.append("self-test: --strict did not fail a pending citation")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: the five cross-domain failures were caught and pending citations "
          "pass unless --strict")
    return 0


def bench() -> int:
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


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--strict", action="store_true",
                        help="fail on a citation whose owner registry has not landed")
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--bench", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if args.bench:
        return bench()
    if not args.check:
        parser.print_help()
        return 0
    ownership = registry.load_ownership()
    problems, pending, counts = registry.check_cross_domain(ownership, args.strict)
    problems.extend(registry.commit_lint())
    for raw_id in pending:
        print(f"PENDING {raw_id}: the owner registry has not landed")
    for problem in problems:
        print(f"FAIL {problem}", file=sys.stderr)
    if problems:
        return 1
    print(f"{counts['registries']} registries, {counts['facts']} facts, "
          f"{len(pending)} pending")
    return 0


if __name__ == "__main__":
    sys.exit(main())
