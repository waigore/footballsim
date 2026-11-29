#!/usr/bin/env python3
"""Check the market constraint registry against its prose mirror and the tiers.

The registry `data/market_constraints.json` is the machine view; the prose page
`data/market_constraints.md` mirrors the wiki page of the same name. `--check`
fails when the two disagree, when an ID repeats, when an entry has neither a
tier nor a deferral, or when a tier is unknown.

Usage:
    python tools/check_market_constraints.py --check --print-summary
    python tools/check_market_constraints.py --alloy tools/formal/market/model.als
    python tools/check_market_constraints.py --oracle tools/market_sim/constraints.gd
    python tools/check_market_constraints.py --self-test
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGISTRY_PATH = ROOT / "data" / "market_constraints.json"
PAGE_PATH = ROOT / "data" / "market_constraints.md"

ID_RE = re.compile(r"^C-[A-Z]+-\d{2}$")
ROW_RE = re.compile(r"^\|\s*(C-[A-Z0-9]+(?:-[A-Z0-9]+)*)\s*\|")
TIERS = ("A", "B", "C")
ALLOY_ID_RE = re.compile(r"\bC-[A-Z0-9]+(?:-[A-Z0-9]+)+\b")
ALLOY_ASSERT_RE = re.compile(r"^\s*assert\s+([A-Za-z0-9_]+)\s*\{")
DEFERRED_TABLE_RE = re.compile(
    r"DEFERRED\s*:?=\s*\[(.*?)\]", re.DOTALL
)


def load_registry(path: Path = REGISTRY_PATH) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{path}: registry is missing")
    except json.JSONDecodeError as error:
        raise SystemExit(f"{path}: not valid JSON ({error})")
    if not isinstance(data, dict) or not isinstance(data.get("predicates"), list):
        raise SystemExit(f"{path}: expected a 'predicates' array")
    return data


def page_ids(path: Path = PAGE_PATH) -> list[str]:
    try:
        text = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        raise SystemExit(f"{path}: prose mirror is missing")
    out: list[str] = []
    for line in text.splitlines():
        match = ROW_RE.match(line.strip())
        if match:
            out.append(match.group(1))
    return out


def validate_entry(entry: dict, seen: set[str]) -> list[str]:
    problems: list[str] = []
    raw_id = str(entry.get("id", ""))
    if not ID_RE.match(raw_id):
        problems.append(f"{raw_id or '<no id>'}: id does not match ^C-[A-Z]+-\\d{{2}}$")
        return problems
    if raw_id in seen:
        problems.append(f"{raw_id}: duplicate id in the registry")
    seen.add(raw_id)
    if not str(entry.get("text", "")).strip():
        problems.append(f"{raw_id}: has no text")
    tiers = entry.get("tiers")
    if not isinstance(tiers, list):
        problems.append(f"{raw_id}: tiers must be a list")
        tiers = []
    for tier in tiers:
        if tier not in TIERS:
            problems.append(f"{raw_id}: tier {tier!r} is not one of A, B, C")
    deferred = entry.get("deferred")
    if not tiers:
        if not isinstance(deferred, dict):
            problems.append(f"{raw_id}: has empty tiers and no deferred block")
        else:
            unblocked = deferred.get("unblocked_by")
            if not isinstance(unblocked, int) or unblocked <= 0:
                problems.append(
                    f"{raw_id}: deferred.unblocked_by must be an issue number"
                )
            if not str(deferred.get("reason", "")).strip():
                problems.append(f"{raw_id}: deferred block has no reason")
    return problems


def check(registry: dict, page: list[str]) -> tuple[list[str], dict]:
    problems: list[str] = []
    seen: set[str] = set()
    counts = {"total": 0, "with_tiers": 0, "deferred": 0}
    registry_ids: list[str] = []
    for entry in registry.get("predicates", []):
        if not isinstance(entry, dict):
            problems.append("a predicate entry is not an object")
            continue
        problems.extend(validate_entry(entry, seen))
        registry_ids.append(str(entry.get("id", "")))
        counts["total"] += 1
        if entry.get("tiers"):
            counts["with_tiers"] += 1
        elif isinstance(entry.get("deferred"), dict):
            counts["deferred"] += 1
    page_set = set(page)
    for raw_id in registry_ids:
        if raw_id and raw_id not in page_set:
            problems.append(f"{raw_id}: in the registry but not on the prose page")
    registry_set = set(registry_ids)
    for raw_id in page:
        if raw_id not in registry_set:
            problems.append(f"{raw_id}: on the prose page but not in the registry")
    return problems, counts


def alloy_asserts(model: str) -> list[tuple[str, str | None]]:
    lines = model.splitlines()
    out: list[tuple[str, str | None]] = []
    for index, line in enumerate(lines):
        match = ALLOY_ASSERT_RE.match(line)
        if not match:
            continue
        found = ALLOY_ID_RE.search(line)
        if found is None and index > 0:
            found = ALLOY_ID_RE.search(lines[index - 1])
        out.append((match.group(1), found.group(0) if found else None))
    return out


def check_alloy(path: Path, registry: dict) -> list[str]:
    if not path.exists():
        print("no model")
        return []
    model = path.read_text(encoding="utf-8")
    declared = set(ALLOY_ID_RE.findall(model))
    known = {str(entry.get("id", "")) for entry in registry.get("predicates", [])}
    problems = [f"{raw_id}: the model declares an ID the registry does not hold"
                for raw_id in sorted(declared - known)]
    for entry in registry.get("predicates", []):
        if "C" in (entry.get("tiers") or []):
            raw_id = str(entry.get("id", ""))
            if raw_id not in declared:
                problems.append(f"{raw_id}: tier C but the model does not declare it")
    for name, raw_id in alloy_asserts(model):
        if raw_id is None:
            problems.append(f"{name}: the model assert carries no C-* ID")
        elif raw_id not in known:
            problems.append(f"{name}: the assert names {raw_id}, which the registry does not hold")
    return problems


def check_oracle(path: Path, registry: dict) -> list[str]:
    if not path.exists():
        print("no oracle")
        return []
    source = path.read_text(encoding="utf-8")
    match = DEFERRED_TABLE_RE.search(source)
    deferred_in_oracle = set(ALLOY_ID_RE.findall(match.group(1))) if match else set()
    deferred_in_registry = {
        str(entry.get("id", ""))
        for entry in registry.get("predicates", [])
        if isinstance(entry.get("deferred"), dict) and not entry.get("tiers")
    }
    return [
        f"{raw_id}: the oracle defers an ID the registry does not defer"
        for raw_id in sorted(deferred_in_oracle - deferred_in_registry)
    ] + [
        f"{raw_id}: the registry defers an ID the oracle does not"
        for raw_id in sorted(deferred_in_registry - deferred_in_oracle)
    ]


SAMPLE_REGISTRY = {
    "version": 1,
    "predicates": [
        {"id": "C-MONEY-01", "text": "x", "tiers": ["A"]},
        {"id": "C-WAGE-01", "text": "y", "tiers": [],
         "deferred": {"reason": "later", "unblocked_by": 598}},
    ],
}


def self_test() -> int:
    page = ["C-MONEY-01", "C-WAGE-01"]
    problems: list[str] = []
    clean, counts = check(SAMPLE_REGISTRY, page)
    if clean:
        problems.extend(f"self-test: a clean registry flagged: {p}" for p in clean)
    if counts != {"total": 2, "with_tiers": 1, "deferred": 1}:
        problems.append(f"self-test: wrong summary {counts}")

    cases = {
        "page_drop": (dict(SAMPLE_REGISTRY), ["C-MONEY-01"]),
        "registry_drop": (dict(SAMPLE_REGISTRY), ["C-MONEY-01", "C-WAGE-01", "C-GHOST-01"]),
    }
    for name, (registry, source_page) in cases.items():
        found, _ = check(registry, source_page)
        if not found:
            problems.append(f"self-test: {name} was not caught")

    duplicate = {"predicates": [SAMPLE_REGISTRY["predicates"][0],
                                SAMPLE_REGISTRY["predicates"][0]]}
    if not check(duplicate, ["C-MONEY-01"])[0]:
        problems.append("self-test: a duplicate id was not caught")

    empty = {"predicates": [{"id": "C-WAGE-01", "text": "y", "tiers": []}]}
    if not check(empty, ["C-WAGE-01"])[0]:
        problems.append("self-test: empty tiers and no deferral was not caught")

    bad_tier = {"predicates": [{"id": "C-MONEY-01", "text": "x", "tiers": ["D"]}]}
    if not check(bad_tier, ["C-MONEY-01"])[0]:
        problems.append("self-test: tier D was not caught")

    with tempfile.TemporaryDirectory() as scratch:
        oracle = Path(scratch) / "oracle.gd"
        oracle.write_text('const DEFERRED := ["C-WAGE-01"]\n', encoding="utf-8")
        if check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: a matching oracle table was flagged")
        oracle.write_text("const DEFERRED := []\n", encoding="utf-8")
        if not check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: a missing oracle deferral was not caught")
        oracle.write_text('const DEFERRED := ["C-GHOST-01"]\n', encoding="utf-8")
        if not check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: an extra oracle deferral was not caught")

        model = Path(scratch) / "model.als"
        model.write_text("sig A {}\nassert NoId { some A }\ncheck NoId\n", encoding="utf-8")
        if not check_alloy(model, SAMPLE_REGISTRY):
            problems.append("self-test: a model assert without an ID was not caught")
        model.write_text("sig A {}\n-- C-MONEY-01\nassert C_MONEY_01 { some A }\n",
                         encoding="utf-8")
        if check_alloy(model, SAMPLE_REGISTRY):
            problems.append("self-test: a model assert with a registry ID was flagged")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: 10 bad shapes caught, a clean registry and oracle passed")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="registry vs prose page")
    parser.add_argument("--print-summary", action="store_true",
                        help="print the counts line and exit")
    parser.add_argument("--alloy", type=Path, help="compare an Alloy model's IDs")
    parser.add_argument("--oracle", type=Path, help="compare the oracle's DEFERRED table")
    parser.add_argument("--page", type=Path, default=PAGE_PATH,
                        help="the prose mirror to compare")
    parser.add_argument("--self-test", action="store_true", help="prove the rules catch samples")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    registry = load_registry()
    exit_code = 0
    if args.check:
        problems, counts = check(registry, page_ids(args.page))
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
        if args.print_summary or not problems:
            print(
                f"{counts['total']} predicates, {counts['with_tiers']} with tiers, "
                f"{counts['deferred']} deferred"
            )
    if args.alloy:
        problems = check_alloy(args.alloy, registry)
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
    if args.oracle:
        problems = check_oracle(args.oracle, registry)
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
    if not (args.check or args.alloy or args.oracle):
        parser.print_help()
        return 0
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
