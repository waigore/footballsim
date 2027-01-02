#!/usr/bin/env python3
"""Fail when a seeded competition silently falls back to a default market row.

Every seeded domestic competition resolves its money through a named row in
`data/market_rules.json`:

* a league needs a revenue multiplier, a ticket price and a prize pool;
* a cup needs a cup prize pool;
* a supercup needs a supercup prize pool.

A missing row does not fail at runtime - `MarketPrize` and `MarketRules` fall
back to the shared defaults - so a nation can ship without its own economy and
only the prize totals look wrong. This lint reads the snapshot and the rules and
names every gap. Continental competitions resolve through the UEFA table (or the
CONMEBOL path) and are out of scope.

Usage:
    python tools/lint/lint_market_rows.py
    python tools/lint/lint_market_rows.py --self-test
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SNAPSHOT_PATH = ROOT / "data" / "pl_snapshot.json"
RULES_PATH = ROOT / "data" / "market_rules.json"

KINDS = ("league", "cup", "supercup", "continental")


def load(path: Path, label: str) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{path}: {label} is missing")
    except json.JSONDecodeError as error:
        raise SystemExit(f"{path}: not valid JSON ({error})")
    if not isinstance(data, dict):
        raise SystemExit(f"{path}: expected an object")
    return data


def kind_of(competition: dict) -> str:
    rules = competition.get("rules") or {}
    return str(rules.get("kind") or "league")


def check(snapshot: dict, rules: dict) -> list[str]:
    revenue = rules.get("revenue", {})
    prize = rules.get("prize", {})
    multipliers = revenue.get("multiplier", {})
    prices = revenue.get("ticket_price", {})
    pools = prize.get("pool", {})
    cups = prize.get("cup", {})
    supers = prize.get("supercup", {})
    problems: list[str] = []
    clause = rules.get("clause", {})
    mandatory = clause.get("mandatory_associations", []) if isinstance(clause, dict) else []
    prohibited = clause.get("prohibited_associations", []) if isinstance(clause, dict) else []
    for association in sorted(set(map(str, mandatory)) & set(map(str, prohibited))):
        problems.append(f"clause.{association}: mandatory and prohibited overlap")
    for competition in snapshot.get("competitions", []):
        cid = str(competition.get("id", ""))
        if cid == "":
            problems.append("a competition has no id")
            continue
        kind = kind_of(competition)
        if kind not in KINDS:
            problems.append(f"{cid}: unknown competition kind {kind!r}")
            continue
        if kind == "continental":
            continue
        missing: list[str] = []
        if kind == "league":
            if cid not in multipliers:
                missing.append("revenue.multiplier")
            if cid not in prices:
                missing.append("revenue.ticket_price")
            if cid not in pools:
                missing.append("prize.pool")
        elif kind == "cup":
            if cid not in cups:
                missing.append("prize.cup")
        elif kind == "supercup":
            if cid not in supers:
                missing.append("prize.supercup")
        for row in missing:
            problems.append(f"{cid}: no {row} row")
    return problems


def self_test() -> int:
    good_rules = {
        "revenue": {
            "multiplier": {"L1": 2.0, "L2": 1.0},
            "ticket_price": {"L1": 20, "L2": 10},
        },
        "prize": {
            "pool": {"L1": 1000, "L2": 500},
            "cup": {"C1": 100},
            "supercup": {"S1": 50},
        },
        "clause": {
            "mandatory_associations": ["ESP"],
            "prohibited_associations": ["FRA"],
        },
    }
    good_snapshot = {
        "competitions": [
            {"id": "L1", "rules": {}},
            {"id": "L2", "rules": {"kind": "league"}},
            {"id": "C1", "rules": {"kind": "cup"}},
            {"id": "S1", "rules": {"kind": "supercup"}},
            {"id": "U1", "rules": {"kind": "continental"}},
        ]
    }
    problems: list[str] = []
    found = check(good_snapshot, good_rules)
    if found:
        problems.extend(f"self-test: a complete seed was flagged: {p}" for p in found)

    cases = {
        "missing_multiplier": ("L1", "revenue.multiplier"),
        "missing_price": ("L2", "revenue.ticket_price"),
        "missing_pool": ("L1", "prize.pool"),
        "missing_cup": ("C1", "prize.cup"),
        "missing_supercup": ("S1", "prize.supercup"),
    }
    for name, (cid, row) in cases.items():
        broken = json.loads(json.dumps(good_rules))
        if row.startswith("revenue."):
            broken["revenue"][row.split(".", 1)[1]].pop(cid, None)
        elif row == "prize.pool":
            broken["prize"]["pool"].pop(cid, None)
        else:
            broken["prize"][row.split(".", 1)[1]].pop(cid, None)
        found = check(good_snapshot, broken)
        if not any(cid in problem and row in problem for problem in found):
            problems.append(f"self-test: {name} was not caught")

    unknown = {"competitions": [{"id": "X1", "rules": {"kind": "friendly"}}]}
    if not check(unknown, good_rules):
        problems.append("self-test: an unknown kind was not caught")

    continental = {"competitions": [{"id": "U2", "rules": {"kind": "continental"}}]}
    if check(continental, good_rules):
        problems.append("self-test: a continental competition was flagged")

    overlap = json.loads(json.dumps(good_rules))
    overlap["clause"]["prohibited_associations"] = ["ESP"]
    if not any("overlap" in problem for problem in check(good_snapshot, overlap)):
        problems.append("self-test: a clause association overlap was not caught")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print(f"self-test: {len(cases) + 3} seeded-row cases proven")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true", help="prove the rules catch their samples")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    snapshot = load(SNAPSHOT_PATH, "the seed snapshot")
    rules = load(RULES_PATH, "the market rules")
    problems = check(snapshot, rules)
    if problems:
        print("\n".join(f"FAIL {problem}" for problem in problems), file=sys.stderr)
        print("Add the missing rows to data/market_rules.json so the competition does not "
              "fall back to the shared default.", file=sys.stderr)
        return 1
    print(f"market rows: OK ({len(snapshot.get('competitions', []))} seeded competitions)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
