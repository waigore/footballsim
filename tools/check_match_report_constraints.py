#!/usr/bin/env python3
"""Check the match-report registry against its prose mirror and the tiers.

The registry `data/match_report_constraints.json` is the machine view; the
prose page `data/match_report_constraints.md` mirrors the wiki page of the same
name. `--check` fails when the two disagree, when an ID repeats, when an entry
has neither a tier nor a deferral, or when a tier is unknown. The report builder
owns the goal-scoring rules and this domain only checks that the clips agree
with the report, so the registry carries no citations.

Usage:
    python tools/check_match_report_constraints.py --check --print-summary
    python tools/check_match_report_constraints.py --plants --print-summary
    python tools/check_match_report_constraints.py --oracle scripts/sim/league/match_report_constraints.gd
    python tools/check_match_report_constraints.py --self-test
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGISTRY_PATH = ROOT / "data" / "match_report_constraints.json"
PAGE_PATH = ROOT / "data" / "match_report_constraints.md"
PLANTS_PATH = ROOT / "data" / "match_report_plants.json"
ORACLE_PATH = ROOT / "scripts" / "sim" / "league" / "match_report_constraints.gd"
DOMAIN = "match-report"

ID_RE = re.compile(r"^C-[A-Z]+-\d{2}$")
ROW_RE = re.compile(r"^\|\s*(C-[A-Z0-9]+(?:-[A-Z0-9]+)*)\s*\|")
TIERS = ("A", "B")
ALLOY_ID_RE = re.compile(r"\bC-[A-Z0-9]+(?:-[A-Z0-9]+)+\b")
DEFERRED_TABLE_RE = re.compile(r"DEFERRED\s*:?=\s*\[(.*?)\]", re.DOTALL)
SCOPES_RE = re.compile(r"const\s+SCOPES\s*:=\s*\[(.*?)\]", re.DOTALL)
PLANT_NAME_RE = re.compile(r"^[a-z][a-z0-9_]*$")
PLANT_FLAGS = ("miss", "fuzz")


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
    if not raw_id.startswith("C-MATCH-"):
        problems.append(f"{raw_id}: the match-report family token must be MATCH")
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
            problems.append(f"{raw_id}: tier {tier!r} is not one of A, B")
    deferred = entry.get("deferred")
    if not tiers:
        if not isinstance(deferred, dict):
            problems.append(f"{raw_id}: has empty tiers and no deferred block")
        else:
            unblocked = deferred.get("unblocked_by")
            if not isinstance(unblocked, int) or unblocked <= 0:
                problems.append(f"{raw_id}: deferred.unblocked_by must be an issue number")
            if not str(deferred.get("reason", "")).strip():
                problems.append(f"{raw_id}: deferred block has no reason")
    owner = entry.get("owner")
    if owner is not None and str(owner) != DOMAIN:
        problems.append(f"{raw_id}: owner {owner!r} must be {DOMAIN!r}")
    if entry.get("cites") is not None:
        problems.append(f"{raw_id}: the report domain owns no citation")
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


def check_oracle(path: Path, registry: dict) -> list[str]:
    if not path.exists():
        return [f"{path}: the oracle file is missing"]
    source = path.read_text(encoding="utf-8")
    match = DEFERRED_TABLE_RE.search(source)
    if match is None:
        return [f"{path}: the oracle declares no DEFERRED table"]
    deferred_in_oracle = set(ALLOY_ID_RE.findall(match.group(1)))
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


def load_plants(path: Path = PLANTS_PATH) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{path}: the plant corpus is missing")
    except json.JSONDecodeError as error:
        raise SystemExit(f"{path}: not valid JSON ({error})")
    if not isinstance(data, dict) or not isinstance(data.get("plants"), list):
        raise SystemExit(f"{path}: expected a 'plants' array")
    return data


def oracle_scopes(path: Path = ORACLE_PATH) -> list[str]:
    try:
        source = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return []
    found = SCOPES_RE.search(source)
    return re.findall(r"\"([a-z_]+)\"", found.group(1)) if found else []


def validate_plant(plant: dict, seen: set[str], registry: dict,
                   scopes: list[str]) -> list[str]:
    problems: list[str] = []
    name = str(plant.get("name", ""))
    if not PLANT_NAME_RE.match(name):
        return [f"{name or '<no name>'}: the plant name is not snake_case"]
    if name in seen:
        problems.append(f"{name}: duplicate name in the corpus")
    seen.add(name)
    expected = plant.get("expected")
    if not isinstance(expected, list) or not expected:
        problems.append(f"{name}: expected must be a non-empty list of ids")
        expected = []
    by_id = {str(entry.get("id", "")): entry for entry in registry.get("predicates", [])}
    for raw_id in expected:
        entry = by_id.get(str(raw_id))
        if entry is None:
            problems.append(f"{name}: {raw_id} is not in the registry")
        elif not entry.get("tiers"):
            problems.append(f"{name}: {raw_id} is deferred, so the plant can never be caught")
    scope = str(plant.get("scope", ""))
    if scope not in scopes:
        problems.append(f"{name}: scope {scope!r} is not one of {', '.join(scopes)}")
    sql = plant.get("sql", [])
    if not isinstance(sql, list):
        problems.append(f"{name}: sql must be a list")
    else:
        for statement in sql:
            if isinstance(statement, str):
                continue
            if not isinstance(statement, dict) or not str(statement.get("sql", "")).strip() \
                    or not isinstance(statement.get("binds", []), list):
                problems.append(f"{name}: a sql entry is neither a string nor a sql/binds object")
                break
    if not isinstance(plant.get("overrides", {}), dict):
        problems.append(f"{name}: overrides must be an object")
    for flag in PLANT_FLAGS:
        if flag in plant and not isinstance(plant[flag], bool):
            problems.append(f"{name}: {flag} must be true or false")
    if plant.get("alloy") is not None:
        problems.append(f"{name}: the report domain has no Alloy model")
    return problems


def check_plants(plants: dict, registry: dict,
                 scopes: list[str]) -> tuple[list[str], dict]:
    problems: list[str] = []
    seen: set[str] = set()
    controls = 0
    for plant in plants.get("plants", []):
        if not isinstance(plant, dict):
            problems.append("a plant entry is not an object")
            continue
        problems.extend(validate_plant(plant, seen, registry, scopes))
        if plant.get("miss"):
            controls += 1
    if controls == 0:
        problems.append(
            "the corpus holds no must-miss control plant (miss: true), so every "
            "caught plant could pass by accident"
        )
    return problems, {"plants": len(seen), "controls": controls}


SAMPLE_REGISTRY = {
    "version": 1,
    "predicates": [
        {"id": "C-MATCH-01", "text": "x", "tiers": ["A"], "owner": "match-report"},
        {"id": "C-MATCH-02", "text": "y", "tiers": [],
         "deferred": {"reason": "later", "unblocked_by": 693}},
    ],
}

SAMPLE_PLANTS = {
    "version": 1,
    "plants": [
        {"name": "clean_plant", "expected": ["C-MATCH-01"], "scope": "clips",
         "sql": ["UPDATE goal_highlight SET source = 'x';"]},
        {"name": "control_plant", "expected": ["C-MATCH-01"], "scope": "clips", "miss": True,
         "sql": ["UPDATE goal_highlight SET source = 'control';"]},
    ],
}


def self_test() -> int:
    page = ["C-MATCH-01", "C-MATCH-02"]
    problems: list[str] = []
    clean, counts = check(SAMPLE_REGISTRY, page)
    if clean:
        problems.extend(f"self-test: a clean registry flagged: {p}" for p in clean)
    if counts != {"total": 2, "with_tiers": 1, "deferred": 1}:
        problems.append(f"self-test: wrong summary {counts}")

    cases = {
        "page_drop": ["C-MATCH-01"],
        "registry_ghost": ["C-MATCH-01", "C-MATCH-02", "C-MATCH-99"],
    }
    for name, source_page in cases.items():
        found, _ = check(SAMPLE_REGISTRY, source_page)
        if not found:
            problems.append(f"self-test: {name} was not caught")

    duplicate = {"predicates": [SAMPLE_REGISTRY["predicates"][0],
                                SAMPLE_REGISTRY["predicates"][0]]}
    if not check(duplicate, ["C-MATCH-01"])[0]:
        problems.append("self-test: a duplicate id was not caught")

    empty = {"predicates": [{"id": "C-MATCH-02", "text": "y", "tiers": []}]}
    if not check(empty, ["C-MATCH-02"])[0]:
        problems.append("self-test: empty tiers and no deferral was not caught")

    bad_tier = {"predicates": [{"id": "C-MATCH-01", "text": "x", "tiers": ["C"]}]}
    if not check(bad_tier, ["C-MATCH-01"])[0]:
        problems.append("self-test: a tier the domain does not run was not caught")

    wrong_family = {"predicates": [{"id": "C-GEOM-01", "text": "x", "tiers": ["A"]}]}
    if not check(wrong_family, ["C-GEOM-01"])[0]:
        problems.append("self-test: a non-MATCH id was not caught")

    wrong_owner = {"predicates": [{"id": "C-MATCH-01", "text": "x", "tiers": ["A"],
                                  "owner": "market"}]}
    if not check(wrong_owner, ["C-MATCH-01"])[0]:
        problems.append("self-test: a wrong owner was not caught")

    bad_cite = {"predicates": [{"id": "C-MATCH-01", "text": "x", "tiers": ["A"],
                                "cites": ["C-ELIG-01"]}]}
    if not check(bad_cite, ["C-MATCH-01"])[0]:
        problems.append("self-test: a citation the report domain does not own was not caught")

    with tempfile.TemporaryDirectory() as scratch:
        oracle = Path(scratch) / "oracle.gd"
        oracle.write_text('const DEFERRED := ["C-MATCH-02"]\n', encoding="utf-8")
        if check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: a matching oracle table was flagged")
        oracle.write_text("const DEFERRED := []\n", encoding="utf-8")
        if not check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: a missing oracle deferral was not caught")
        oracle.write_text('const DEFERRED := ["C-MATCH-99"]\n', encoding="utf-8")
        if not check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: an extra oracle deferral was not caught")

    scopes = ["clips"]
    clean_plants, plant_counts = check_plants(SAMPLE_PLANTS, SAMPLE_REGISTRY, scopes)
    if clean_plants:
        problems.extend(f"self-test: a clean corpus flagged: {p}" for p in clean_plants)
    if plant_counts != {"plants": 2, "controls": 1}:
        problems.append(f"self-test: wrong plant summary {plant_counts}")

    no_control = {"plants": [SAMPLE_PLANTS["plants"][0]]}
    if not check_plants(no_control, SAMPLE_REGISTRY, scopes)[0]:
        problems.append("self-test: a corpus with no control plant was not caught")

    plant_cases = {
        "ghost_id": {"plants": [{"name": "ghost_plant", "expected": ["C-MATCH-99"],
                                 "scope": "clips"}]},
        "deferred_id": {"plants": [{"name": "deferred_plant", "expected": ["C-MATCH-02"],
                                    "scope": "clips"}]},
        "unknown_scope": {"plants": [{"name": "scope_plant", "expected": ["C-MATCH-01"],
                                      "scope": "moon"}]},
        "duplicate_name": {"plants": [SAMPLE_PLANTS["plants"][0],
                                      SAMPLE_PLANTS["plants"][0]]},
        "stray_alloy": {"plants": [{"name": "alloy_plant", "expected": ["C-MATCH-01"],
                                    "scope": "clips",
                                    "alloy": {"broken": "no_such_variant"}}]},
    }
    for name, corpus in plant_cases.items():
        corpus = {"plants": corpus["plants"] + [SAMPLE_PLANTS["plants"][1]]}
        found, _ = check_plants(corpus, SAMPLE_REGISTRY, scopes)
        if not found:
            problems.append(f"self-test: plant case {name} was not caught")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: the bad registry, plant and oracle shapes were caught")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="registry vs prose page")
    parser.add_argument("--plants", action="store_true",
                        help="the plant corpus vs the registry and scopes")
    parser.add_argument("--print-summary", action="store_true",
                        help="print the counts line and exit")
    parser.add_argument("--oracle", type=Path, help="compare the oracle's DEFERRED table")
    parser.add_argument("--page", type=Path, default=PAGE_PATH,
                        help="the prose mirror to compare")
    parser.add_argument("--self-test", action="store_true", help="prove the rules catch samples")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    registry = load_registry()
    exit_code = 0
    if args.check or args.plants:
        problems: list[str] = []
        counts = {"total": 0, "with_tiers": 0, "deferred": 0}
        plant_counts = {"plants": 0, "controls": 0}
        if args.check:
            registry_problems, counts = check(registry, page_ids(args.page))
            problems.extend(registry_problems)
        if args.plants:
            plants = load_plants()
            scopes = oracle_scopes()
            plant_problems, plant_counts = check_plants(plants, registry, scopes)
            problems.extend(plant_problems)
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
        if args.print_summary or not problems:
            print(
                f"{counts['total']} predicates, {counts['with_tiers']} with tiers, "
                f"{counts['deferred']} deferred, {plant_counts['plants']} plants, "
                f"{plant_counts['controls']} controls"
            )
    if args.oracle:
        problems = check_oracle(args.oracle, registry)
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
    if not (args.check or args.plants or args.oracle):
        parser.print_help()
        return 0
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
