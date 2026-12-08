#!/usr/bin/env python3
"""Check the market constraint registry against its prose mirror and the tiers.

The registry `data/market_constraints.json` is the machine view; the prose page
`data/market_constraints.md` mirrors the wiki page of the same name. `--check`
fails when the two disagree, when an ID repeats, when an entry has neither a
tier nor a deferral, or when a tier is unknown.

Usage:
    python tools/constraints/check_market_constraints.py --check --print-summary
    python tools/constraints/check_market_constraints.py --plants --print-summary
    python tools/constraints/check_market_constraints.py --alloy tools/formal/market/model.als
    python tools/constraints/check_market_constraints.py --oracle scripts/sim/market/market_constraints.gd
    python tools/constraints/check_market_constraints.py --self-test
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY_PATH = ROOT / "data" / "market_constraints.json"
PAGE_PATH = ROOT / "data" / "market_constraints.md"
PLANTS_PATH = ROOT / "data" / "market_plants.json"
BROKEN_DIR = ROOT / "tools" / "formal" / "market" / "broken"
ORACLE_PATH = ROOT / "scripts" / "sim" / "market" / "market_constraints.gd"
CONSUMER_PATHS = (
    ROOT / "tools" / "market_sim" / "constraints.gd",
    ROOT / "tools" / "market_sim" / "fuzz.gd",
    ROOT / "tests" / "test_market_constraints.gd",
)

ID_RE = re.compile(r"^C-[A-Z]+-\d{2}$")
ROW_RE = re.compile(r"^\|\s*(C-[A-Z0-9]+(?:-[A-Z0-9]+)*)\s*\|")
TIERS = ("A", "B", "C")
ALLOY_ID_RE = re.compile(r"\bC-[A-Z0-9]+(?:-[A-Z0-9]+)+\b")
ALLOY_ASSERT_RE = re.compile(r"^\s*assert\s+([A-Za-z0-9_]+)\s*\{")
DEFERRED_TABLE_RE = re.compile(
    r"DEFERRED\s*:?=\s*\[(.*?)\]", re.DOTALL
)
SCOPES_RE = re.compile(r"const\s+SCOPES\s*:=\s*\[(.*?)\]", re.DOTALL)
PLANT_NAME_RE = re.compile(r"^[a-z][a-z0-9_]*$")
PROBE_RE = re.compile(r"_probe\(\s*\"([a-z0-9_]+)\"")
PLANTS_TABLE_RE = re.compile(r"const\s+PLANTS\s*:=")
PLANT_FLAGS = ("month", "red", "silent", "gate", "fuzz", "prize", "miss")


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
    needs_deferred = not tiers or ("C" in tiers and "A" not in tiers)
    if needs_deferred:
        if not isinstance(deferred, dict):
            if not tiers:
                problems.append(f"{raw_id}: has empty tiers and no deferred block")
            else:
                problems.append(
                    f"{raw_id}: tier C without A needs a deferred block "
                    f"(model-ahead gap) or add A"
                )
        else:
            unblocked = deferred.get("unblocked_by")
            if not isinstance(unblocked, int) or unblocked <= 0:
                problems.append(
                    f"{raw_id}: deferred.unblocked_by must be an issue number"
                )
            if not str(deferred.get("reason", "")).strip():
                problems.append(f"{raw_id}: deferred block has no reason")
    elif isinstance(deferred, dict):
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
        tiers = entry.get("tiers") or []
        if tiers:
            counts["with_tiers"] += 1
        model_ahead = (
            isinstance(entry.get("deferred"), dict)
            and "C" in tiers
            and "A" not in tiers
        )
        if (isinstance(entry.get("deferred"), dict) and not tiers) or model_ahead:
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


def validate_plant(plant: dict, seen: set[str], registry: dict, scopes: list[str],
                   broken_dir: Path = BROKEN_DIR) -> list[str]:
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
        sql = []
    else:
        for statement in sql:
            if isinstance(statement, str):
                continue
            if not isinstance(statement, dict) or not str(statement.get("sql", "")).strip() \
                    or not isinstance(statement.get("binds", []), list):
                problems.append(
                    f"{name}: a sql entry is neither a string nor a sql/binds object"
                )
                break
    if not isinstance(plant.get("overrides", {}), dict):
        problems.append(f"{name}: overrides must be an object")
    for flag in PLANT_FLAGS:
        if flag in plant and not isinstance(plant[flag], bool):
            problems.append(f"{name}: {flag} must be true or false")
    if plant.get("fuzz") and not sql:
        problems.append(f"{name}: a fuzz plant needs sql to land")
    alloy = plant.get("alloy")
    if alloy is not None:
        broken = str(alloy.get("broken", "")) if isinstance(alloy, dict) else ""
        if not broken:
            problems.append(f"{name}: alloy needs a broken variant name")
        elif broken_dir.is_dir() and not (broken_dir / f"{broken}.als").is_file():
            problems.append(
                f"{name}: alloy.broken {broken} names no {broken_dir.name}/{broken}.als"
            )
    return problems


def check_plants(plants: dict, registry: dict, scopes: list[str],
                 broken_dir: Path = BROKEN_DIR) -> tuple[list[str], dict]:
    problems: list[str] = []
    seen: set[str] = set()
    mapped: set[str] = set()
    covered: set[str] = set()
    controls = 0
    for plant in plants.get("plants", []):
        if not isinstance(plant, dict):
            problems.append("a plant entry is not an object")
            continue
        problems.extend(validate_plant(plant, seen, registry, scopes, broken_dir))
        if plant.get("miss"):
            controls += 1
            continue
        alloy = plant.get("alloy")
        broken = ""
        if isinstance(alloy, dict) and alloy.get("broken"):
            broken = str(alloy["broken"])
            mapped.add(broken)
        if broken:
            for raw_id in plant.get("expected", []):
                covered.add(str(raw_id))
    if broken_dir.is_dir():
        for path in sorted(broken_dir.glob("*.als")):
            if path.stem not in mapped:
                problems.append(f"{path.stem}: the broken variant has no plant to prove it")
    if controls == 0:
        problems.append(
            "the corpus holds no must-miss control plant (miss: true), so every "
            "caught plant could pass by accident"
        )
    for entry in registry.get("predicates", []):
        if not isinstance(entry, dict):
            continue
        if "C" not in (entry.get("tiers") or []):
            continue
        raw_id = str(entry.get("id", ""))
        if raw_id not in covered:
            problems.append(
                f"{raw_id}: tier C needs a non-miss plant with alloy.broken "
                f"(shared Alloy↔oracle witness)"
            )
    return problems, {"plants": len(seen), "alloy": len(mapped), "controls": controls}


def check_consumers(plants: dict, sources: dict[Path, str]) -> list[str]:
    names = {
        str(plant.get("name", ""))
        for plant in plants.get("plants", [])
        if isinstance(plant, dict)
    }
    problems: list[str] = []
    for path, source in sources.items():
        try:
            label = path.relative_to(ROOT).as_posix()
        except ValueError:
            label = path.name
        if "MarketPlants" not in source:
            problems.append(f"{label}: the consumer does not load the plant corpus")
            continue
        if PLANTS_TABLE_RE.search(source):
            problems.append(f"{label}: the consumer keeps a second plant table")
        for probe in PROBE_RE.findall(source):
            if probe not in names:
                problems.append(f"{label}: _probe({probe}) is not a corpus plant")
    return problems


SAMPLE_REGISTRY = {
    "version": 1,
    "predicates": [
        {"id": "C-MONEY-01", "text": "x", "tiers": ["A"]},
        {"id": "C-WAGE-01", "text": "y", "tiers": [],
         "deferred": {"reason": "later", "unblocked_by": 598}},
    ],
}

SAMPLE_PLANTS = {
    "version": 1,
    "plants": [
        {"name": "clean_plant", "expected": ["C-MONEY-01"], "scope": "deal",
         "sql": ["UPDATE deal SET state = 'agreed' WHERE id = ?;"],
         "alloy": {"broken": "real_variant"}},
        {"name": "control_plant", "expected": ["C-MONEY-01"], "scope": "deal", "miss": True,
         "sql": ["UPDATE deal SET war_id = 'control_plant' WHERE id = ?;"]},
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

    model_ahead = {"predicates": [{"id": "C-MONEY-01", "text": "x", "tiers": ["C"]}]}
    if not check(model_ahead, ["C-MONEY-01"])[0]:
        problems.append("self-test: tier C without A and no deferral was not caught")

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
        oracle.unlink()
        if not check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: a missing oracle file was not caught")
        oracle.write_text("const SCOPES := []\n", encoding="utf-8")
        if not check_oracle(oracle, SAMPLE_REGISTRY):
            problems.append("self-test: an oracle with no DEFERRED table was not caught")

        model = Path(scratch) / "model.als"
        model.write_text("sig A {}\nassert NoId { some A }\ncheck NoId\n", encoding="utf-8")
        if not check_alloy(model, SAMPLE_REGISTRY):
            problems.append("self-test: a model assert without an ID was not caught")
        model.write_text("sig A {}\n-- C-MONEY-01\nassert C_MONEY_01 { some A }\n",
                         encoding="utf-8")
        if check_alloy(model, SAMPLE_REGISTRY):
            problems.append("self-test: a model assert with a registry ID was flagged")

    scopes = ["deal", "world", "month", "boot"]
    with tempfile.TemporaryDirectory() as scratch:
        broken_dir = Path(scratch) / "broken"
        broken_dir.mkdir()
        (broken_dir / "real_variant.als").write_text("module broken\n", encoding="utf-8")
        clean_plants, plant_counts = check_plants(SAMPLE_PLANTS, SAMPLE_REGISTRY, scopes,
                                                  broken_dir)
        if clean_plants:
            problems.extend(f"self-test: a clean corpus flagged: {p}" for p in clean_plants)
        if plant_counts != {"plants": 2, "alloy": 1, "controls": 1}:
            problems.append(f"self-test: wrong plant summary {plant_counts}")

        no_control = {"plants": [SAMPLE_PLANTS["plants"][0]]}
        if not check_plants(no_control, SAMPLE_REGISTRY, scopes, broken_dir)[0]:
            problems.append("self-test: a corpus with no control plant was not caught")

        bad_miss = {"plants": [SAMPLE_PLANTS["plants"][0],
                                {"name": "bad_miss", "expected": ["C-MONEY-01"],
                                 "scope": "deal", "miss": "yes"}]}
        if not check_plants(bad_miss, SAMPLE_REGISTRY, scopes, broken_dir)[0]:
            problems.append("self-test: a non-boolean miss flag was not caught")

        plant_cases = {
            "ghost_id": {"plants": [{"name": "ghost_plant", "expected": ["C-GHOST-01"],
                                     "scope": "deal"}]},
            "deferred_id": {"plants": [{"name": "deferred_plant", "expected": ["C-WAGE-01"],
                                        "scope": "deal"}]},
            "unknown_scope": {"plants": [{"name": "scope_plant", "expected": ["C-MONEY-01"],
                                          "scope": "moon"}]},
            "duplicate_name": {"plants": [SAMPLE_PLANTS["plants"][0],
                                          SAMPLE_PLANTS["plants"][0]]},
            "no_expectation": {"plants": [{"name": "empty_plant", "expected": [],
                                           "scope": "deal"}]},
            "missing_broken": {"plants": [{"name": "alloy_plant", "expected": ["C-MONEY-01"],
                                           "scope": "deal",
                                           "alloy": {"broken": "no_such_variant"}}]},
            "orphan_broken": {"plants": [{"name": "unmapped_plant",
                                          "expected": ["C-MONEY-01"], "scope": "deal"}]},
        }
        for name, corpus in plant_cases.items():
            corpus = {"plants": corpus["plants"] + [SAMPLE_PLANTS["plants"][1]]}
            found, _ = check_plants(corpus, SAMPLE_REGISTRY, scopes, broken_dir)
            if not found:
                problems.append(f"self-test: plant case {name} was not caught")

        tier_c_registry = {"version": 1, "predicates": [
            {"id": "C-MONEY-01", "text": "x", "tiers": ["A", "C"]},
        ]}
        no_witness = {"plants": [
            {"name": "plain_plant", "expected": ["C-MONEY-01"], "scope": "deal",
             "sql": ["UPDATE deal SET state = 'agreed' WHERE id = ?;"]},
            SAMPLE_PLANTS["plants"][1],
        ]}
        if not any("alloy.broken" in p for p in check_plants(
                no_witness, tier_c_registry, scopes, broken_dir)[0]):
            problems.append("self-test: a tier-C id without alloy.broken was not caught")

        consumer = Path(scratch) / "consumer.gd"
        consumer.write_text("extends RefCounted\nstatic func _probe() -> void:\n"
                            "\tpass\n", encoding="utf-8")
        if not check_consumers(SAMPLE_PLANTS, {consumer: consumer.read_text(encoding="utf-8")}):
            problems.append("self-test: a consumer that skips the corpus was not caught")
        consumer.write_text("var corpus = MarketPlants.all()\nconst PLANTS := {}\n",
                            encoding="utf-8")
        if not check_consumers(SAMPLE_PLANTS, {consumer: consumer.read_text(encoding="utf-8")}):
            problems.append("self-test: a reappeared PLANTS table was not caught")
        consumer.write_text("var corpus = MarketPlants.all()\n"
                            "static func _probe() -> void:\n\t_probe(\"ghost_plant\")\n",
                            encoding="utf-8")
        if not check_consumers(SAMPLE_PLANTS, {consumer: consumer.read_text(encoding="utf-8")}):
            problems.append("self-test: a probe of an unknown plant was not caught")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: the bad registry, plant, oracle and consumer shapes were caught")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="registry vs prose page")
    parser.add_argument("--plants", action="store_true",
                        help="the plant corpus vs the registry, scopes, Alloy maps and consumers")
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
    plants = load_plants()
    scopes = oracle_scopes()
    exit_code = 0
    if args.check or args.plants:
        problems: list[str] = []
        counts = {"total": 0, "with_tiers": 0, "deferred": 0}
        if args.check:
            registry_problems, counts = check(registry, page_ids(args.page))
            problems.extend(registry_problems)
        plant_problems, plant_counts = check_plants(plants, registry, scopes)
        problems.extend(plant_problems)
        problems.extend(check_consumers(
            plants, {path: path.read_text(encoding="utf-8")
                     for path in CONSUMER_PATHS if path.is_file()}))
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
        if args.print_summary or not problems:
            print(
                f"{counts['total']} predicates, {counts['with_tiers']} with tiers, "
                f"{counts['deferred']} deferred, {plant_counts['plants']} plants, "
                f"{plant_counts['controls']} controls, {plant_counts['alloy']} alloy maps"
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
    if not (args.check or args.plants or args.alloy or args.oracle):
        parser.print_help()
        return 0
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
