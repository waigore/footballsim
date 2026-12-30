#!/usr/bin/env python3
"""Shared validation for every constraint registry.

One schema, one checker (#676). Each ``data/<domain>_constraints.json`` is the
machine view and ``data/<domain>_constraints.md`` its offline prose mirror.
``data/constraint_ownership.json`` names the single owner of each shared fact,
so a domain cites a fact instead of restating it.

This module is the source of the rules. ``tools/constraints/check.py`` is the one
family CLI: ``--domain <slug>`` dispatches a domain here (:func:`main_for`) or to
its bespoke module (:data:`CUSTOM_MODULES`), and ``--all``/``--fuzz`` cover the
cross-domain pass and the Tier B gate. A domain is config, not a script.
"""

from __future__ import annotations

import argparse
import importlib
import json
import re
import sys
import tempfile
import time
from functools import partial
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

ID_RE = re.compile(r"^C-[A-Z]+-\d{2}$")
ROW_RE = re.compile(r"^\|\s*(C-[A-Z0-9]+(?:-[A-Z0-9]+)*)\s*\|")
TIERS = ("A", "B", "C")
ALLOY_ID_RE = re.compile(r"\bC-[A-Z0-9]+(?:-[A-Z0-9]+)+\b")
ALLOY_ASSERT_RE = re.compile(r"^\s*assert\s+([A-Za-z0-9_]+)\s*\{")
DEFERRED_TABLE_RE = re.compile(r"DEFERRED\s*:?=\s*\[(.*?)\]", re.DOTALL)
SCOPES_RE = re.compile(r"const\s+SCOPES\s*:=\s*\[(.*?)\]", re.DOTALL)
PLANT_NAME_RE = re.compile(r"^[a-z][a-z0-9_]*$")
PLANT_FLAGS = ("miss", "fuzz", "month", "red", "silent", "gate", "prize")
PROBE_RE = re.compile(r"_probe\(\s*\"([a-z0-9_]+)\"")
PLANTS_TABLE_RE = re.compile(r"const\s+PLANTS\s*:=")

DOMAINS = {
    "market": {"slug": "market", "family": None,
               "oracle": "scripts/sim/market/market_constraints.gd",
               "consumers": ("tools/market_sim/constraints.gd",
                             "tools/market_sim/fuzz.gd",
                             "tests/test_market_constraints.gd"),
               "corpus": "MarketPlants",
               "plants_on_check": True},
    "availability": {"slug": "availability", "family": "AVAIL",
                     "oracle": "scripts/sim/league/availability_constraints.gd",
                     "require_model": True},
    "lineup": {"slug": "lineup", "family": "LINEUP",
               "oracle": "scripts/sim/league/lineup_constraints.gd"},
    "season-geometry": {"slug": "season_geometry", "family": "GEOM",
                        "oracle": "scripts/sim/league/geometry_constraints.gd"},
    "rollover": {"slug": "rollover", "family": "ROLL",
                 "oracle": "scripts/sim/league/rollover_constraints.gd"},
    "substitutions": {"slug": "substitutions", "family": "SUB",
                      "oracle": "scripts/sim/match_engine/substitutions_constraints.gd"},
    "fixtures": {"slug": "fixtures", "family": "FIX",
                 "oracle": "scripts/sim/league/fixtures_constraints.gd"},
    "match-report": {"slug": "match_report", "family": "MATCH",
                     "oracle": "scripts/sim/league/match_report_constraints.gd"},
    "interest": {"slug": "interest", "family": "INT",
                 "oracle": "scripts/sim/league/interest_constraints.gd"},
    "player-interest": {"slug": "player_interest", "family": "PINT",
                        "oracle": "scripts/sim/league/player_interest_constraints.gd"},
    "knockout": {"slug": "knockout", "family": "KO",
                 "oracle": "scripts/sim/league/knockout_constraints.gd"},
    "match-phase": {"slug": "match_phase", "family": "PHASE",
                    "oracle": "scripts/sim/match_engine/match_phase_constraints.gd"},
    "match-contact": {"slug": "match_contact", "family": "CONTACT",
                      "oracle": "scripts/sim/match_engine/match_contact_constraints.gd"},
    "match-clock": {"slug": "match_clock", "family": "CLOCK",
                    "oracle": "scripts/sim/match_engine/match_clock_constraints.gd"},
    "handball": {"slug": "handball", "family": "HANDBALL",
                 "oracle": "scripts/sim/match_engine/handball_constraints.gd"},
    "added-time": {"slug": "added_time", "family": "ADDED",
                   "oracle": "scripts/sim/match_engine/added_time_constraints.gd"},
    "fouls": {"slug": "fouls", "family": "FOUL",
              "oracle": "scripts/sim/match_engine/fouls_constraints.gd"},
    "conditions": {"slug": "conditions", "family": "COND",
                   "oracle": "scripts/sim/shared/conditions_constraints.gd"},
    "stamina": {"slug": "stamina", "family": "STAM",
                "oracle": "scripts/sim/league/stamina_constraints.gd"},
    "uefa-access": {"slug": "uefa_access", "family": "UEFA",
                    "oracle": "scripts/sim/league/uefa_access_constraints.gd"},
    "conmebol-access": {"slug": "conmebol_access", "family": "CONM",
                        "oracle": "scripts/sim/league/conmebol_access_constraints.gd"},
    "afc-access": {"slug": "afc_access", "family": "AFC",
                   "oracle": "scripts/sim/league/afc_access_constraints.gd"},
    "league-setup": {"slug": "league_setup", "family": "SETUP",
                     "oracle": "scripts/sim/league/league_setup_constraints.gd"},
    "jobs": {"slug": "jobs", "family": "JOB",
             "oracle": "scripts/sim/jobs/jobs_constraints.gd"},
    "season-advance": {"slug": "season_advance", "family": "ADV",
                       "oracle": "scripts/sim/league/season_advance_constraints.gd"},
    "match-shape": {"slug": "match_shape", "family": "SHAPE",
                    "oracle": "scripts/sim/match_engine/match_shape_constraints.gd"},
    "marking": {"slug": "marking", "family": "MARK",
                "oracle": "scripts/sim/shared/marking_constraints.gd"},
    "match-movement": {"slug": "match_movement", "family": "MOVE",
                       "oracle": "scripts/sim/match_engine/match_movement_constraints.gd"},
    "live-attrs": {"slug": "live_attrs", "family": "ATTR",
                   "oracle": "scripts/sim/match_engine/attr_live_constraints.gd"},
    "development": {"slug": "development", "family": "DEV",
                    "oracle": "scripts/sim/development/development_constraints.gd"},
    "dugout": {"slug": "dugout", "family": "DUG",
               "oracle": "scripts/sim/match_engine/dugout_constraints.gd"},
    "pass-volume": {"slug": "pass_volume", "family": "PASS",
                    "oracle": "scripts/sim/match_engine/pass_volume_constraints.gd"},
    "friendlies": {"slug": "friendlies", "family": "FRIEND",
                   "oracle": "scripts/sim/league/friendlies_constraints.gd"},
    "storyline": {"slug": "storyline", "family": "STORY",
                  "oracle": "scripts/sim/league/storyline_constraints.gd"},
    "pulse": {"slug": "pulse", "family": "PULSE",
              "oracle": "scripts/sim/league/pulse_constraints.gd"},
    "match-narrative": {"slug": "match_narrative", "family": "NARR",
                        "oracle": "scripts/sim/commentary/commentary_constraints.gd"},
    "match-trace": {"slug": "match_trace", "family": "TRACE",
                    "oracle": "scripts/sim/match_engine/match_trace_constraints.gd"},
    "feeder-network": {"slug": "feeder_network", "family": "FEED",
                       "oracle": "scripts/sim/market/feeder_network_constraints.gd"},
    "stat-cohorts": {"slug": "stat_cohorts", "family": "STAT",
                     "oracle": "scripts/sim/league/stat_cohort_constraints.gd"},
    "news": {"slug": "news", "family": "NHUB",
             "oracle": "scripts/sim/news/news_constraints.gd"},
    "seed-ratings": {"slug": "seed_ratings", "family": "SEED"},
}

OWNERSHIP_PATH = ROOT / "data" / "constraint_ownership.json"

CUSTOM_MODULES = {
    "league-setup": "domain_league_setup",
    "seed-ratings": "domain_seed_ratings",
}


def slug_index() -> dict[str, str]:
    """Map every registry slug and domain key to its domain key."""
    out: dict[str, str] = {}
    for domain, meta in DOMAINS.items():
        out[domain] = domain
        out[meta["slug"]] = domain
    return out


def resolve_domain(identifier: str) -> str:
    domain = slug_index().get(str(identifier))
    if domain is None:
        known = ", ".join(sorted(DOMAINS))
        raise SystemExit(f"unknown domain {identifier!r}; choose one of {known}")
    return domain


def runner_for(domain: str):
    """The callable that runs one domain: its bespoke module, else :func:`main_for`."""
    module_name = CUSTOM_MODULES.get(domain)
    if module_name is None:
        return partial(main_for, domain)
    module = importlib.import_module(module_name)
    return module.main


def run_domain(identifier: str, argv: list[str] | None = None, root: Path = ROOT) -> int:
    domain = resolve_domain(identifier)
    runner = runner_for(domain)
    if domain in CUSTOM_MODULES:
        return runner(argv)
    return runner(argv, root)


def domain_paths(domain: str, root: Path = ROOT) -> dict:
    slug = DOMAINS[domain]["slug"]
    data = root / "data"
    oracle = DOMAINS[domain].get("oracle") or ""
    return {
        "registry": data / f"{slug}_constraints.json",
        "page": data / f"{slug}_constraints.md",
        "plants": data / f"{slug}_plants.json",
        "broken": root / "tools" / "formal" / slug / "broken",
        "model": root / "tools" / "formal" / slug / "model.als",
        "oracle": (root / oracle) if oracle else data / f".{slug}_no_oracle",
        "ownership": root / "data" / "constraint_ownership.json",
    }


def load_json(path: Path, label: str) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{path}: {label} is missing")
    except json.JSONDecodeError as error:
        raise SystemExit(f"{path}: not valid JSON ({error})")
    if not isinstance(data, dict):
        raise SystemExit(f"{path}: expected a JSON object")
    return data


def load_registry(domain: str, root: Path = ROOT) -> dict:
    path = domain_paths(domain, root)["registry"]
    data = load_json(path, "registry")
    if not isinstance(data.get("predicates"), list):
        raise SystemExit(f"{path}: expected a 'predicates' array")
    return data


def load_plants(domain: str, root: Path = ROOT) -> dict:
    path = domain_paths(domain, root)["plants"]
    data = load_json(path, "plant corpus")
    if not isinstance(data.get("plants"), list):
        raise SystemExit(f"{path}: expected a 'plants' array")
    return data


def page_ids(path: Path) -> list[str]:
    if not path.exists():
        raise SystemExit(f"{path}: prose mirror is missing")
    out: list[str] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        match = ROW_RE.match(line.strip())
        if match:
            out.append(match.group(1))
    return out


def load_ownership(root: Path = ROOT) -> dict:
    return load_json(root / "data" / "constraint_ownership.json", "ownership map")


def ownership_index(ownership: dict) -> dict[str, dict]:
    out: dict[str, dict] = {}
    for fact in ownership.get("facts", []):
        if isinstance(fact, dict):
            out[str(fact.get("id", ""))] = fact
    return out


def _deferred_problems(raw_id: str, deferred: dict) -> list[str]:
    problems: list[str] = []
    unblocked = deferred.get("unblocked_by")
    if not isinstance(unblocked, int) or unblocked <= 0:
        problems.append(f"{raw_id}: deferred.unblocked_by must be an issue number")
    if not str(deferred.get("reason", "")).strip():
        problems.append(f"{raw_id}: deferred block has no reason")
    return problems


def is_fully_deferred(entry: dict) -> bool:
    return isinstance(entry.get("deferred"), dict) and not entry.get("tiers")


def is_model_ahead(entry: dict) -> bool:
    tiers = entry.get("tiers") or []
    return (
        isinstance(entry.get("deferred"), dict)
        and "C" in tiers
        and "A" not in tiers
    )


def _landed_entries(owner: str, root: Path = ROOT) -> dict[str, dict] | None:
    path = domain_paths(owner, root)["registry"]
    if not path.is_file():
        return None
    try:
        registry = load_registry(owner, root)
    except SystemExit:
        return {}
    return {str(entry.get("id", "")): entry for entry in registry.get("predicates", [])
            if isinstance(entry, dict)}


def validate_entry(entry: dict, seen: set[str], domain: str,
                   ownership: dict, root: Path = ROOT) -> tuple[list[str], list[str]]:
    problems: list[str] = []
    pending: list[str] = []
    raw_id = str(entry.get("id", ""))
    if not ID_RE.match(raw_id):
        problems.append(f"{raw_id or '<no id>'}: id does not match ^C-[A-Z]+-\\d{{2}}$")
        return problems, pending
    family = DOMAINS[domain]["family"]
    if family is not None and not raw_id.startswith(f"C-{family}-"):
        problems.append(f"{raw_id}: the {domain} family token must be {family}")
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
            problems.extend(_deferred_problems(raw_id, deferred))
    elif isinstance(deferred, dict):
        problems.extend(_deferred_problems(raw_id, deferred))
    owner = entry.get("owner", domain)
    if str(owner) != domain:
        problems.append(f"{raw_id}: owner {owner!r} must be {domain!r} (its registry)")
    facts = ownership_index(ownership)
    cites = entry.get("cites")
    if cites is None:
        return problems, pending
    if not isinstance(cites, list):
        return problems + [f"{raw_id}: cites must be a list"], pending
    for cite in cites:
        text = str(cite)
        if not ID_RE.match(text):
            problems.append(f"{raw_id}: cite {text!r} is not a C-* id")
            continue
        if family is not None and text.startswith(f"C-{family}-"):
            problems.append(f"{raw_id}: cites its own family {text}")
            continue
        fact = facts.get(text)
        if fact is None:
            problems.append(f"{raw_id}: cite {text} is not in the ownership map")
            continue
        if str(fact.get("owner", "")) == domain:
            problems.append(f"{raw_id}: cite {text} is owned by its own domain")
            continue
        owner_domain = str(fact.get("owner", ""))
        if owner_domain not in DOMAINS:
            problems.append(f"{raw_id}: cite {text} names an unknown owner {owner_domain!r}")
            continue
        entries = _landed_entries(owner_domain, root)
        if entries is None:
            pending.append(text)
            continue
        cited = entries.get(text)
        if cited is None:
            problems.append(f"{raw_id}: cite {text} is absent from {owner_domain}'s registry")
        elif not cited.get("tiers"):
            problems.append(f"{raw_id}: cites {text}, which {owner_domain} defers")
    return problems, pending


def check(domain: str, ownership: dict, page: list[str] | None = None,
          root: Path = ROOT) -> tuple[list[str], dict, list[str]]:
    registry = load_registry(domain, root)
    if page is None:
        page = page_ids(domain_paths(domain, root)["page"])
    problems: list[str] = []
    pending: list[str] = []
    seen: set[str] = set()
    counts = {"total": 0, "with_tiers": 0, "deferred": 0}
    registry_ids: list[str] = []
    for entry in registry.get("predicates", []):
        if not isinstance(entry, dict):
            problems.append("a predicate entry is not an object")
            continue
        entry_problems, entry_pending = validate_entry(entry, seen, domain, ownership, root)
        problems.extend(entry_problems)
        pending.extend(entry_pending)
        registry_ids.append(str(entry.get("id", "")))
        counts["total"] += 1
        if entry.get("tiers"):
            counts["with_tiers"] += 1
        if is_fully_deferred(entry) or is_model_ahead(entry):
            counts["deferred"] += 1
    page_set = set(page)
    for raw_id in registry_ids:
        if raw_id and raw_id not in page_set:
            problems.append(f"{raw_id}: in the registry but not on the prose page")
    registry_set = set(registry_ids)
    for raw_id in page:
        if raw_id not in registry_set:
            problems.append(f"{raw_id}: on the prose page but not in the registry")
    return problems, counts, sorted(set(pending))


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


def check_alloy(path: Path, registry: dict, require: bool = False) -> list[str]:
    if not path.exists():
        if require:
            return [f"{path}: the model is missing"]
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


def oracle_scopes(path: Path) -> list[str]:
    try:
        source = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return []
    found = SCOPES_RE.search(source)
    return re.findall(r"\"([a-z_]+)\"", found.group(1)) if found else []


def validate_plant(plant: dict, seen: set[str], registry: dict, scopes: list[str],
                   broken_dir: Path) -> list[str]:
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
    if plant.get("fuzz") and not sql:
        problems.append(f"{name}: a fuzz plant needs sql to land")
    alloy = plant.get("alloy")
    if alloy is not None:
        broken = str(alloy.get("broken", "")) if isinstance(alloy, dict) else ""
        if not broken:
            problems.append(f"{name}: alloy needs a broken variant name")
        elif broken_dir.is_dir() and not (broken_dir / f"{broken}.als").is_file():
            problems.append(f"{name}: alloy.broken {broken} names no {broken_dir.name}/{broken}.als")
    return problems


def check_plants(plants: dict, registry: dict, scopes: list[str],
                 broken_dir: Path) -> tuple[list[str], dict]:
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


def check_consumers(plants: dict, sources: dict[Path, str], corpus: str) -> list[str]:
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
        if corpus not in source:
            problems.append(f"{label}: the consumer does not load the plant corpus")
            continue
        if PLANTS_TABLE_RE.search(source):
            problems.append(f"{label}: the consumer keeps a second plant table")
        for probe in PROBE_RE.findall(source):
            if probe not in names:
                problems.append(f"{label}: _probe({probe}) is not a corpus plant")
    return problems


def normalized(text: str) -> str:
    return re.sub(r"[^a-z0-9 ]", "", str(text).lower()).replace(" ", "")


def check_ownership(ownership: dict) -> list[str]:
    problems: list[str] = []
    domains = ownership.get("domains")
    if not isinstance(domains, list) or not domains:
        return ["ownership: 'domains' must be a non-empty list"]
    known = {str(domain) for domain in domains}
    missing = sorted(known - set(DOMAINS))
    problems.extend(f"ownership: unknown domain {domain!r}" for domain in missing)
    facts = ownership.get("facts")
    if not isinstance(facts, list):
        return problems + ["ownership: 'facts' must be a list"]
    seen: set[str] = set()
    for fact in facts:
        if not isinstance(fact, dict):
            problems.append("ownership: a fact entry is not an object")
            continue
        raw_id = str(fact.get("id", ""))
        if not ID_RE.match(raw_id):
            problems.append(f"ownership: {raw_id or '<no id>'} does not match ^C-[A-Z]+-\\d{{2}}$")
            continue
        if raw_id in seen:
            problems.append(f"ownership: {raw_id} repeats")
        seen.add(raw_id)
        owner = str(fact.get("owner", ""))
        if owner not in known:
            problems.append(f"ownership: {raw_id} names an unknown owner {owner!r}")
        cited_by = fact.get("cited_by", [])
        if not isinstance(cited_by, list):
            problems.append(f"ownership: {raw_id} cited_by must be a list")
            continue
        for citer in cited_by:
            if str(citer) not in known:
                problems.append(f"ownership: {raw_id} is cited by unknown {citer!r}")
            if str(citer) == owner:
                problems.append(f"ownership: {raw_id} is cited by its own owner {owner!r}")
    return problems


def _landed_domains(ownership: dict, root: Path = ROOT) -> list[str]:
    out: list[str] = []
    for domain in ownership.get("domains", []):
        if str(domain) not in DOMAINS:
            continue
        if domain_paths(str(domain), root)["registry"].is_file():
            out.append(str(domain))
    return out


def check_cross_domain(ownership: dict, strict: bool = False,
                       root: Path = ROOT) -> tuple[list[str], list[str], dict]:
    problems = check_ownership(ownership)
    pending: list[str] = []
    facts = ownership_index(ownership)
    seen_ids: dict[str, str] = {}
    texts: dict[str, str] = {}
    entries_by_domain: dict[str, dict] = {}
    counts = {"registries": 0, "facts": len(facts), "pending": 0}
    for domain in _landed_domains(ownership, root):
        registry = load_registry(domain, root)
        page = page_ids(domain_paths(domain, root)["page"])
        domain_problems, _, domain_pending = check(domain, ownership, page, root)
        problems.extend(domain_problems)
        pending.extend(domain_pending)
        counts["registries"] += 1
        entries = {}
        for entry in registry.get("predicates", []):
            if not isinstance(entry, dict):
                continue
            raw_id = str(entry.get("id", ""))
            entries[raw_id] = entry
            if raw_id in seen_ids and seen_ids[raw_id] != domain:
                problems.append(
                    f"{raw_id}: repeats across {seen_ids[raw_id]} and {domain}")
            seen_ids[raw_id] = domain
            key = normalized(entry.get("text", ""))
            if key:
                if key in texts and texts[key] != domain:
                    problems.append(
                        f"{raw_id}: the same fact text appears in {texts[key]} and {domain}")
                texts[key] = domain
            fact = facts.get(raw_id)
            if fact is None:
                problems.append(f"{raw_id}: is in {domain}'s registry but not the ownership map")
            elif str(fact.get("owner", "")) != domain:
                problems.append(
                    f"{raw_id}: {domain}'s file declares it but the ownership map gives "
                    f"{fact.get('owner')!r}")
        entries_by_domain[domain] = entries
    for raw_id, fact in facts.items():
        owner = str(fact.get("owner", ""))
        if owner not in DOMAINS:
            continue
        if not domain_paths(owner, root)["registry"].is_file():
            continue
        if raw_id not in entries_by_domain.get(owner, {}):
            problems.append(f"{raw_id}: {owner} owns it but its registry does not hold it")
    pending = sorted(set(pending))
    counts["pending"] = len(pending)
    if strict and pending:
        problems.extend(f"{raw_id}: citation is pending (owner registry has not landed)"
                        for raw_id in pending)
    return problems, pending, counts


def orphan_registries(root: Path = ROOT) -> list[str]:
    """Every ``data/<slug>_constraints.json`` must map to a registered domain."""
    slugs = {meta["slug"] for meta in DOMAINS.values()}
    problems: list[str] = []
    for path in sorted((root / "data").glob("*_constraints.json")):
        slug = path.name[: -len("_constraints.json")]
        if slug not in slugs:
            problems.append(
                f"{path.name}: the registry has no domain (slug {slug!r} is not in DOMAINS)")
    return problems


def commit_lint(root: Path = ROOT) -> list[str]:
    """The settle and rollover commits may hook constraints only through one call."""
    problems: list[str] = []
    targets = {
        "season_settle": [root / "scripts" / "sim" / "league" / "season_settle.gd"],
        "season_rollover": sorted(
            (root / "scripts" / "sim" / "season_bridge").glob("season_rollover*.gd")
        ),
    }
    for label, paths in targets.items():
        if not paths:
            problems.append(f"{label}: the commit file is missing")
            continue
        for path in paths:
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                stripped = line.strip()
                if "ConstraintOracles.after" in stripped:
                    continue
                if re.search(r"\b(MarketConstraints|LineupConstraints|RolloverConstraints|"
                             r"SubstitutionsConstraints|FixturesConstraints|"
                             r"AvailabilityConstraints|SeasonGeometryConstraints|"
                             r"MatchReportConstraints|LeagueSetupConstraints)\b", stripped):
                    problems.append(
                        f"{path.name}:{number}: a domain touches the commit site directly; "
                        "register a check with ConstraintOracles.after")
    return problems


def _fmt(counts: dict, plant_counts: dict) -> str:
    return (
        f"{counts['total']} predicates, {counts['with_tiers']} with tiers, "
        f"{counts['deferred']} deferred, {plant_counts['plants']} plants, "
        f"{plant_counts['controls']} controls, {plant_counts['alloy']} alloy maps"
    )


def main_for(domain: str, argv: list[str] | None = None, root: Path = ROOT) -> int:
    parser = argparse.ArgumentParser(description=f"Check the {domain} constraint registry.")
    parser.add_argument("--check", action="store_true", help="registry vs prose page")
    parser.add_argument("--plants", action="store_true", help="the plant corpus vs the registry")
    parser.add_argument("--print-summary", action="store_true")
    parser.add_argument("--alloy", type=Path)
    parser.add_argument("--oracle", type=Path)
    parser.add_argument("--page", type=Path)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test(domain, root)
    paths = domain_paths(domain, root)
    ownership = load_ownership(root)
    registry = load_registry(domain, root)
    exit_code = 0
    counts = {"total": 0, "with_tiers": 0, "deferred": 0}
    plant_counts = {"plants": 0, "controls": 0, "alloy": 0}
    if args.check or args.plants:
        problems: list[str] = []
        pending: list[str] = []
        if args.check:
            page = page_ids(args.page or paths["page"])
            found, counts, pending = check(domain, ownership, page, root)
            problems.extend(found)
        if args.plants or (args.check and DOMAINS[domain].get("plants_on_check")):
            plants = load_plants(domain, root)
            scopes = oracle_scopes(paths["oracle"])
            plant_problems, plant_counts = check_plants(plants, registry, scopes, paths["broken"])
            problems.extend(plant_problems)
            consumers = DOMAINS[domain].get("consumers")
            if consumers:
                symbol = str(DOMAINS[domain].get("corpus", ""))
                sources = {
                    path: path.read_text(encoding="utf-8")
                    for path in (root / rel for rel in consumers) if path.is_file()
                }
                problems.extend(check_consumers(plants, sources, symbol))
        for raw_id in pending:
            print(f"PENDING {raw_id}: the owner registry has not landed")
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        if problems:
            exit_code = 1
        if args.print_summary or not problems:
            print(_fmt(counts, plant_counts))
    if args.alloy:
        require = bool(DOMAINS[domain].get("require_model", False))
        problems = check_alloy(args.alloy, registry, require=require)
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


def self_test(domain: str, root: Path = ROOT) -> int:
    problems: list[str] = []
    family = DOMAINS[domain]["family"]
    other = "availability" if domain != "availability" else "market"
    first = f"C-{family}-01" if family else "C-MONEY-01"
    second = f"C-{family}-02" if family else "C-WAGE-01"
    pending_id = "C-MONEY-99" if other == "market" else "C-AVAIL-99"
    sample_ownership = {
        "version": 1,
        "domains": [domain, other],
        "facts": [
            {"id": first, "owner": domain, "cited_by": []},
            {"id": second, "owner": domain, "cited_by": []},
        ],
    }
    with tempfile.TemporaryDirectory() as scratch:
        scratch_root = Path(scratch)
        paths = domain_paths(domain, scratch_root)
        paths["registry"].parent.mkdir(parents=True)
        (scratch_root / "data" / "constraint_ownership.json").write_text(
            json.dumps(sample_ownership), encoding="utf-8")
        registry = {"version": 1, "predicates": [
            {"id": first, "text": "x", "tiers": ["A"]},
            {"id": second, "text": "y", "tiers": [],
             "deferred": {"reason": "later", "unblocked_by": 676}},
        ]}
        paths["registry"].write_text(json.dumps(registry), encoding="utf-8")
        paths["page"].write_text(f"| {first} | x | A |\n| {second} | y | - |\n",
                                 encoding="utf-8")
        clean, counts, pending = check(domain, sample_ownership, None, scratch_root)
        if clean:
            problems.extend(f"self-test: a clean registry flagged: {p}" for p in clean)
        if pending:
            problems.append(f"self-test: a clean registry is pending: {pending}")
        if counts != {"total": 2, "with_tiers": 1, "deferred": 1}:
            problems.append(f"self-test: wrong summary {counts}")
        cases = {
            "page_drop": [first],
            "registry_ghost": [first, second, f"C-{family or 'X'}-99"],
        }
        for name, page in cases.items():
            if not check(domain, sample_ownership, page, scratch_root)[0]:
                problems.append(f"self-test: {name} was not caught")
        seen: set[str] = set()
        validate_entry(registry["predicates"][0], seen, domain, sample_ownership, scratch_root)
        if not validate_entry(registry["predicates"][0], seen, domain, sample_ownership,
                              scratch_root)[0]:
            problems.append("self-test: a duplicate id was not caught")
        empty = {"id": second, "text": "y", "tiers": []}
        if not validate_entry(empty, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: empty tiers and no deferral was not caught")
        model_ahead = {"id": first, "text": "x", "tiers": ["C"]}
        if not validate_entry(model_ahead, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: tier C without A and no deferral was not caught")
        model_ahead_ok = {
            "id": first, "text": "x", "tiers": ["C"],
            "deferred": {"reason": "oracle later", "unblocked_by": 847},
        }
        if validate_entry(model_ahead_ok, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: a model-ahead deferred block was flagged")
        bad_tier = {"id": first, "text": "x", "tiers": ["D"]}
        if not validate_entry(bad_tier, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: tier D was not caught")
        if family is not None:
            wrong_family = {"id": "C-ZZZ-01", "text": "x", "tiers": ["A"]}
            if not validate_entry(wrong_family, set(), domain, sample_ownership,
                                  scratch_root)[0]:
                problems.append("self-test: a wrong family token was not caught")
        wrong_owner = {"id": first, "text": "x", "tiers": ["A"], "owner": other}
        if not validate_entry(wrong_owner, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: a wrong owner was not caught")
        self_cite = {"id": first, "text": "x", "tiers": ["A"], "cites": [second]}
        if not validate_entry(self_cite, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: a self-citation was not caught")
        bad_cite = {"id": first, "text": "x", "tiers": ["A"], "cites": ["eligibility"]}
        if not validate_entry(bad_cite, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: a malformed citation was not caught")
        absent_cite = {"id": first, "text": "x", "tiers": ["A"], "cites": ["C-GHOST-01"]}
        if not validate_entry(absent_cite, set(), domain, sample_ownership, scratch_root)[0]:
            problems.append("self-test: a citation absent from the map was not caught")
        pending_ownership = {"version": 1, "domains": [domain, other],
                             "facts": [{"id": pending_id, "owner": other,
                                        "cited_by": [domain]}]}
        pending_entry = {"id": first, "text": "x", "tiers": ["A"], "cites": [pending_id]}
        _, pending = validate_entry(pending_entry, set(), domain, pending_ownership,
                                    scratch_root)
        if pending != [pending_id]:
            problems.append(f"self-test: a pending citation was not reported ({pending})")

        oracle_paths = domain_paths(domain, scratch_root)
        oracle_paths["oracle"].parent.mkdir(parents=True, exist_ok=True)
        oracle_paths["oracle"].write_text(f'const DEFERRED := ["{second}"]\n'
                                          f'const SCOPES := ["sample"]\n', encoding="utf-8")
        if check_oracle(oracle_paths["oracle"], registry):
            problems.append("self-test: a matching oracle table was flagged")
        oracle_paths["oracle"].write_text('const DEFERRED := []\n', encoding="utf-8")
        if not check_oracle(oracle_paths["oracle"], registry):
            problems.append("self-test: a missing oracle deferral was not caught")

        model = scratch_root / "model.als"
        model.write_text("sig A {}\nassert NoId { some A }\ncheck NoId\n", encoding="utf-8")
        if not check_alloy(model, registry):
            problems.append("self-test: a model assert without an ID was not caught")
        model.write_text(f"sig A {{}}\n// {first}\nassert {first.replace('-', '_')} {{ some A }}\n",
                         encoding="utf-8")
        if check_alloy(model, registry):
            problems.append("self-test: a model assert with a registry ID was flagged")

        broken_dir = domain_paths(domain, scratch_root)["broken"]
        broken_dir.mkdir(parents=True)
        (broken_dir / "real_variant.als").write_text("module broken\n", encoding="utf-8")
        sample_plants = {"version": 1, "plants": [
            {"name": "clean_plant", "expected": [first], "scope": "sample",
             "sql": ["UPDATE t SET x = 1 WHERE id = ?;"], "alloy": {"broken": "real_variant"}},
            {"name": "control_plant", "expected": [first], "scope": "sample", "miss": True,
             "sql": ["UPDATE t SET y = y WHERE id = ?;"]},
        ]}
        plant_problems, plant_counts = check_plants(sample_plants, registry, ["sample"],
                                                    broken_dir)
        if plant_problems:
            problems.extend(f"self-test: a clean corpus flagged: {p}" for p in plant_problems)
        if plant_counts != {"plants": 2, "alloy": 1, "controls": 1}:
            problems.append(f"self-test: wrong plant summary {plant_counts}")
        no_control = {"plants": [sample_plants["plants"][0]]}
        if not check_plants(no_control, registry, ["sample"], broken_dir)[0]:
            problems.append("self-test: a corpus with no control plant was not caught")
        ghost_plant = {"plants": [
            {"name": "ghost_plant", "expected": ["C-GHOST-99"], "scope": "sample"},
            sample_plants["plants"][1]]}
        if not check_plants(ghost_plant, registry, ["sample"], broken_dir)[0]:
            problems.append("self-test: a plant id absent from the registry was not caught")
        bad_scope = {"plants": [
            {"name": "scope_plant", "expected": [first], "scope": "moon"},
            sample_plants["plants"][1]]}
        if not check_plants(bad_scope, registry, ["sample"], broken_dir)[0]:
            problems.append("self-test: an unknown scope was not caught")
        tier_c_registry = {"version": 1, "predicates": [
            {"id": first, "text": "x", "tiers": ["A", "C"]},
        ]}
        no_witness = {"plants": [
            {"name": "plain_plant", "expected": [first], "scope": "sample",
             "sql": ["UPDATE t SET x = 1 WHERE id = ?;"]},
            sample_plants["plants"][1],
        ]}
        if not any("alloy.broken" in p for p in check_plants(
                no_witness, tier_c_registry, ["sample"], broken_dir)[0]):
            problems.append("self-test: a tier-C id without alloy.broken was not caught")
        bad_flag = {"plants": [
            {"name": "bad_miss", "expected": [first], "scope": "sample", "miss": "yes"},
            sample_plants["plants"][1]]}
        if not check_plants(bad_flag, registry, ["sample"], broken_dir)[0]:
            problems.append("self-test: a non-boolean plant flag was not caught")

        consumers = DOMAINS[domain].get("consumers")
        if consumers:
            symbol = str(DOMAINS[domain].get("corpus", ""))
            sample = {"plants": [{"name": "clean_plant", "expected": [first],
                                  "scope": "sample"}]}
            consumer = scratch_root / "consumer.gd"
            consumer.write_text("extends RefCounted\nstatic func _probe() -> void:\n\tpass\n",
                                encoding="utf-8")
            if not check_consumers(sample, {consumer: consumer.read_text(encoding="utf-8")},
                                   symbol):
                problems.append("self-test: a consumer that skips the corpus was not caught")
            consumer.write_text(f"var corpus = {symbol}.all()\nconst PLANTS := {{}}\n",
                                encoding="utf-8")
            if not check_consumers(sample, {consumer: consumer.read_text(encoding="utf-8")},
                                   symbol):
                problems.append("self-test: a reappeared PLANTS table was not caught")
            consumer.write_text(f"var corpus = {symbol}.all()\nstatic func _probe() -> void:\n"
                                "\t_probe(\"ghost_plant\")\n", encoding="utf-8")
            if not check_consumers(sample, {consumer: consumer.read_text(encoding="utf-8")},
                                   symbol):
                problems.append("self-test: a probe of an unknown plant was not caught")

    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print(f"self-test: the {domain} registry, plant, oracle and model shapes were caught")
    return 0
