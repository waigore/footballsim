#!/usr/bin/env python3
"""Thin CLI over the shared constraint registry checker, plus a data proof.

``--check``/``--plants``/``--oracle``/``--self-test`` are the shared
``constraints_registry`` pass. ``--prove`` runs the setup predicates over
the shipped region records and every plant override, so the cascade rule is
proved against the data rather than only declared. Custom club plants patch the
shipped ``data/custom_club_example.json`` and must break C-SETUP-06; placement,
excision and load plants carry their own cases for C-SETUP-08..10. Custom
competition plants patch ``data/custom_competition_example.json`` for C-SETUP-11.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sqlite3
import sys
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import custom_competition_proof  # noqa: E402
from constraints_registry import ROOT, main_for  # noqa: E402

REGIONS_PATH = ROOT / "data" / "league_regions.json"
PLANTS_PATH = ROOT / "data" / "league_setup_plants.json"
TIERS_PATH = ROOT / "scripts" / "data" / "league_pyramid_links.gd"
SEED_PATH = ROOT / "data" / "pl_seed.sqlite"
EXAMPLE_PATH = ROOT / "data" / "custom_club_example.json"
COMPETITION_PATH = ROOT / "data" / "custom_competition_example.json"
FORMATIONS_PATH = ROOT / "scripts" / "data" / "formations.gd"
RATINGS_PATH = ROOT / "data" / "fc_ratings.json"
STATURES_PATH = ROOT / "data" / "custom_club_statures.json"
NAMES_PATH = ROOT / "data" / "youth_names.json"
NATIONS_PATH = ROOT / "data" / "nationalities.json"
CORE_FIELDS = ("name", "number", "role", "age", "nationality", "height", "ovr")
FACE_COLUMNS = {"pace": "pac", "shooting": "sho", "passing": "pas",
                "dribbling": "dri", "defending": "def", "physic": "phy"}
KEEPER_COLUMNS = {"div": "gk_div", "han": "gk_han", "kic": "gk_kic", "ref": "gk_ref",
                  "spd": "gk_spd"}
LOCK_KEYS = {"lock", "locks", "locked", "lock_state"}
NAME_CAP = 32
FULL_CAP = 64
PROFILE_WESTERN = "western_single"
PROFILE_HISPANIC = "hispanic_dual"
PROFILE_LUSOPHONE = "lusophone"
PROFILE_EAST_WESTERN = "east_asian_western_order"
PROFILE_EAST_FAMILY = "east_asian_family_first"
PROFILES = (PROFILE_WESTERN, PROFILE_HISPANIC, PROFILE_LUSOPHONE, PROFILE_EAST_WESTERN,
            PROFILE_EAST_FAMILY)
NATION_ALIASES = {"french guiana": "guyana", "comoros islands": "comoros",
                  "turkey": "türkiye"}
REFERENCE_DATE = (2026, 7, 1)
_MIRROR_CACHE: dict = {}
CLUB_FORMAT = "footballsim.custom_club"
CLUB_VERSION = 2
MAX_PLAYER_NAME = 32
MAX_PLAYER_FULL_NAME = 64
FINANCE_KEYS = ("cash", "revenue_base", "wage_budget", "reputation")
AWAY_PATTERNS = ("solid", "halves", "stripes", "hoops", "sash")
HEX_RE = re.compile(r"^#(?:[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$")
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
ROLES_RE = re.compile(r"CANONICAL_ROLES\s*:=\s*\[(.*?)\]", re.DOTALL)

OFF = ""
TIERS_RE = re.compile(r'"([^"]+)"\s*:\s*\[([^\]]*)\]')


def chains() -> dict[str, list[str]]:
    source = TIERS_PATH.read_text(encoding="utf-8")
    start = source.index("const BUILT_IN")
    block = source[start:source.index("}", start)]
    out: dict[str, list[str]] = {}
    for country, body in TIERS_RE.findall(block):
        out[country] = [part.strip().strip('"') for part in body.split(",") if part.strip()]
    return out


def regions(path: Path = REGIONS_PATH) -> list[dict]:
    document = json.loads(path.read_text(encoding="utf-8"))
    rows = [row for row in document.get("regions", []) if isinstance(row, dict)]
    return sorted(rows, key=lambda row: int(row.get("order", 0)))


def seeded_league_countries(path: Path = SEED_PATH) -> list[str]:
    if not path.is_file():
        return []
    out: list[str] = []
    with sqlite3.connect(f"file:{path}?mode=ro", uri=True) as db:
        for (country, rules) in db.execute("SELECT country, rules FROM competition;"):
            try:
                parsed = json.loads(rules or "{}")
            except json.JSONDecodeError:
                parsed = {}
            if str(parsed.get("kind", "league")) != "league":
                continue
            if country and country not in out:
                out.append(country)
    return out


def region_problems(rows: list[dict], seeded: list[str]) -> list[str]:
    problems: list[str] = []
    seen: dict[str, str] = {}
    for row in rows:
        for country in row.get("countries", []):
            if country in seen:
                problems.append(
                    f"C-SETUP-01: {country} is listed in {seen[country]} and {row.get('id')}")
                continue
            seen[country] = str(row.get("id", ""))
    for country in seeded:
        if country not in seen:
            problems.append(f"C-SETUP-01: {country} sits in no region")
    return problems


def close_up(wanted: list[str], table: dict[str, list[str]]) -> list[str]:
    keep: list[str] = []
    for cid in wanted:
        country = next((c for c in table if cid in table[c]), "")
        if country == "":
            if cid not in keep:
                keep.append(cid)
            continue
        depth = table[country].index(cid)
        for tier in table[country][: depth + 1]:
            if tier not in keep:
                keep.append(tier)
    ordered: list[str] = []
    for country in table:
        for tier in table[country]:
            if tier in keep:
                ordered.append(tier)
    for cid in keep:
        if cid not in ordered:
            ordered.append(cid)
    return ordered


def floor_set(floors: dict[str, str]) -> list[str]:
    return close_up([str(floor) for floor in floors.values() if str(floor) != OFF], chains())


def shipped_ids() -> list[str]:
    return [str(cid) for tiers in chains().values() for cid in tiers]


def world_payload_problems(case: dict) -> list[str]:
    problems: list[str] = []
    floors = case.get("floors", {}) or {}
    competitions = case.get("competitions", []) or []
    full = [str(cid) for cid in (case.get("full", []) or [])]
    replaced = {str(cid) for cid in (case.get("replaced", []) or [])}
    customs = [str(cid) for cid in (case.get("custom_leagues", []) or [])]
    shipped = shipped_ids()
    seen: dict[str, bool] = {}
    for raw in competitions:
        cid = str(raw)
        if cid in seen:
            message = f"C-SETUP-02: {cid} appears twice in a world payload"
            if message not in problems:
                problems.append(message)
            continue
        seen[cid] = True
    expected_full: list[str] = []
    for raw in floor_set(floors):
        cid = str(raw)
        if cid in replaced:
            continue
        if cid in shipped or cid in customs:
            if cid not in expected_full:
                expected_full.append(cid)
    for cid in customs:
        if cid not in expected_full:
            expected_full.append(cid)
    if not expected_full:
        problems.append("C-SETUP-02: a world payload needs at least one Full league")
    if full != expected_full:
        problems.append(
            f"C-SETUP-02: the Full leagues {full} do not equal the floor close-up "
            f"{expected_full}")
    for cid in full:
        if cid not in competitions:
            problems.append(
                f"C-SETUP-02: Full league {cid} is missing from the world payload")
    expected_world = [cid for cid in shipped if cid not in replaced]
    for cid in customs:
        if cid not in expected_world:
            expected_world.append(cid)
    for cid in expected_world:
        if cid not in competitions:
            problems.append(
                f"C-SETUP-02: {cid} is an active shipped league but is missing "
                "from the world payload")
    for raw in competitions:
        cid = str(raw)
        if cid not in expected_world:
            problems.append(
                f"C-SETUP-02: {cid} is in the world payload but is not an active league")
    if len(competitions) >= len(full) and full \
            and [str(cid) for cid in competitions[:len(full)]] != full:
        problems.append(
            "C-SETUP-02: Full leagues do not come first in the world payload order")
    details = case.get("details")
    if isinstance(details, dict):
        for raw in competitions:
            key = str(raw)
            if key not in details:
                problems.append(
                    f"C-SETUP-02: {key} has no detail in the world payload")
                continue
            detail = str(details[key])
            if detail not in ("full", "fast"):
                problems.append(f"C-SETUP-02: {key} has invalid detail {detail}")
                continue
            wanted = "full" if key in full else "fast"
            if detail != wanted:
                problems.append(
                    f"C-SETUP-02: {key} carries detail {detail} but belongs in {wanted}")
    for country in case.get("cups", []) or []:
        if str(floors.get(str(country), OFF)) == OFF:
            problems.append(f"C-SETUP-03: {country} runs cups with no floor")
    if not competitions:
        problems.append("C-SETUP-03: the payload carries no competition")
    return problems


def payload_problems(case: dict) -> list[str]:
    if bool(case.get("world", False)):
        return world_payload_problems(case)
    floors = case.get("floors", {}) or {}
    competitions = case.get("competitions", []) or []
    cups = case.get("cups", []) or []
    problems: list[str] = []
    derived = floor_set(floors)
    for cid in derived:
        if cid not in competitions:
            problems.append(f"C-SETUP-02: {cid} is in the close-up but not the payload")
    for cid in competitions:
        if cid not in derived:
            problems.append(f"C-SETUP-02: {cid} is in the payload but not the close-up")
    for country in cups:
        if str(floors.get(str(country), OFF)) == OFF:
            problems.append(f"C-SETUP-03: {country} runs cups with no floor")
    if not competitions:
        problems.append("C-SETUP-03: the payload carries no competition")
    return problems


CUP_KINDS = ("cup", "supercup")
CONFEDERATION_IDS = {
    "UEFA": ["UCL", "UEL", "UECL"],
    "CONMEBOL": ["LIB", "SUD", "REC"],
    "AFC": ["ACLE", "ACL2"],
}


def shipped_cups(path: Path = SEED_PATH) -> dict[str, str]:
    out: dict[str, str] = {}
    if not path.is_file():
        return out
    with sqlite3.connect(f"file:{path}?mode=ro", uri=True) as db:
        for (cid, country, rules) in db.execute(
                "SELECT id, country, rules FROM competition;"):
            try:
                parsed = json.loads(rules or "{}")
            except json.JSONDecodeError:
                parsed = {}
            if str(parsed.get("kind", "league")) in CUP_KINDS:
                out[str(cid)] = str(country)
    return out


def shipped_continentals(path: Path = SEED_PATH) -> list[str]:
    out: list[str] = []
    if not path.is_file():
        return out
    with sqlite3.connect(f"file:{path}?mode=ro", uri=True) as db:
        for (cid, rules) in db.execute("SELECT id, rules FROM competition;"):
            try:
                parsed = json.loads(rules or "{}")
            except json.JSONDecodeError:
                parsed = {}
            if str(parsed.get("kind", "league")) == "continental":
                out.append(str(cid))
    return out


def region_of(confederation: str) -> str:
    for record in regions():
        continental = record.get("continental", {}) or {}
        if str(continental.get("id", "")) == confederation:
            return str(record.get("id", ""))
    return ""


def continental_region(competition_id: str) -> str:
    for confederation, ids in CONFEDERATION_IDS.items():
        if competition_id in ids:
            return region_of(confederation)
    return ""


def cup_world_detail(country: str, full: list[str], cups_on: bool, off: list[str]) -> str:
    if not cups_on:
        return "fast"
    if country == "" or country in off:
        return "fast"
    for league_id in chains().get(country, []):
        if league_id in full:
            return "full"
    return "fast"


def world_cups_problems(case: dict) -> list[str]:
    problems: list[str] = []
    details = case.get("cup_details")
    if not isinstance(details, dict):
        return problems
    full = [str(cid) for cid in (case.get("full", []) or [])]
    cups_on = bool(case.get("cups_on", False))
    off = [str(country) for country in (case.get("cups_off", []) or [])]
    customs = [str(cid) for cid in (case.get("custom_cups", []) or [])]
    shipped = shipped_cups()
    for cid in shipped:
        if cid not in details:
            problems.append(
                f"C-SETUP-03: a world save does not activate shipped cup {cid}")
    for cid in customs:
        if cid not in details:
            problems.append(
                f"C-SETUP-03: a world save does not activate custom cup {cid}")
    for raw in details:
        cid = str(raw)
        custom = cid in customs
        if not custom and cid not in shipped:
            problems.append(
                f"C-SETUP-03: cup {cid} is active without being shipped or installed")
            continue
        detail = str(details[raw])
        if detail not in ("full", "fast"):
            problems.append(f"C-SETUP-03: cup {cid} has invalid detail {detail}")
            continue
        wanted = "full" if custom else cup_world_detail(
            shipped[cid], full, cups_on, off)
        if detail != wanted:
            problems.append(
                f"C-SETUP-03: cup {cid} carries detail {detail} but belongs in {wanted}")
    return problems


def region_full(full: list[str], region_id: str) -> bool:
    for record in regions():
        if str(record.get("id", "")) != region_id:
            continue
        for country in record.get("countries", []):
            for league_id in chains().get(str(country), []):
                if league_id in full:
                    return True
    return False


def world_continental_problems(case: dict) -> list[str]:
    problems: list[str] = []
    details = case.get("continental_details")
    if not isinstance(details, dict):
        return problems
    full = [str(cid) for cid in (case.get("full", []) or [])]
    toggles = case.get("toggles", {}) or {}
    shipped = shipped_continentals()
    for cid in shipped:
        if cid not in details:
            problems.append(
                f"C-SETUP-05: a world save does not activate continental competition {cid}")
    for raw in details:
        cid = str(raw)
        if cid not in shipped:
            problems.append(
                f"C-SETUP-05: {cid} is active without being a shipped continental competition")
            continue
        detail = str(details[raw])
        if detail not in ("full", "fast"):
            problems.append(f"C-SETUP-05: {cid} carries invalid detail {detail}")
            continue
        region_id = continental_region(cid)
        live = bool(toggles.get(region_id, False))
        wanted = "full" if live and region_full(full, region_id) else "fast"
        if detail != wanted:
            problems.append(
                f"C-SETUP-05: {cid} carries detail {detail} but belongs in {wanted}")
    return problems


def toggle_problems(case: dict) -> list[str]:
    problems: list[str] = []
    floors = case.get("floors", {}) or {}
    if not floors or "toggles" not in case:
        return problems
    toggles = case.get("toggles", {}) or {}
    for record in regions():
        region_id = str(record.get("id", ""))
        if not (record.get("continental") or {}):
            continue
        live = any(str(floors.get(str(country), OFF)) != OFF
                   for country in record.get("countries", []))
        if bool(toggles.get(region_id, False)) and not live:
            problems.append(
                f"C-SETUP-05: {region_id}'s continental toggle is live with no floor set")
    return problems


def legacy_cups_problems(case: dict) -> list[str]:
    problems: list[str] = []
    details = case.get("cup_details")
    if not isinstance(details, dict):
        return problems
    for raw in details:
        if str(details[raw]) != "full":
            problems.append(
                f"C-SETUP-03: a legacy save's cup {raw} is not in Full detail")
    return problems


def legacy_continental_problems(case: dict) -> list[str]:
    problems: list[str] = []
    details = case.get("continental_details")
    if not isinstance(details, dict):
        return problems
    for raw in details:
        if str(details[raw]) != "full":
            problems.append(
                f"C-SETUP-05: a legacy save's continental competition {raw} is not in Full detail")
    return problems


def continental_problems(case: dict) -> list[str]:
    if case.get("legacy"):
        return legacy_continental_problems(case)
    problems: list[str] = []
    if case.get("world"):
        problems.extend(world_continental_problems(case))
    problems.extend(toggle_problems(case))
    return problems


def detail_problems(case: dict) -> list[str]:
    if case.get("legacy"):
        return legacy_cups_problems(case)
    if not case.get("world"):
        return []
    return world_cups_problems(case)


def is_iso_date(value: object) -> bool:
    if not isinstance(value, str) or len(value) != 10:
        return False
    if value[4] != "-" or value[7] != "-":
        return False
    return all(value[i].isdigit() for i in (0, 1, 2, 3, 5, 6, 8, 9))


def add_years(text: str, years: int) -> str:
    if not is_iso_date(text):
        return text
    year = int(text[:4]) + years
    tail = text[4:]
    if tail == "-02-29" and not (year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)):
        tail = "-03-01"
    return f"{year:04d}{tail}"


def walk_dates(value: object):
    if isinstance(value, dict):
        for item in value.values():
            yield from walk_dates(item)
    elif isinstance(value, list):
        for item in value:
            yield from walk_dates(item)
    elif is_iso_date(value):
        yield value


def base_span(rules: dict) -> tuple[str, str]:
    dates = list(walk_dates(rules))
    if not dates:
        return ("", "")
    return (min(dates), max(dates))


def classify_rules(rules: dict, start: str) -> dict:
    want = start if start in ("europe", "south_america") else "europe"
    edge = "2026-07-01" if want == "europe" else "2026-01-01"
    base_start, base_end = base_span(rules)
    if not base_start or not base_end:
        return {"mode": "opening", "years": 0, "epoch": edge, "start": "", "end": ""}
    if base_start <= edge <= base_end:
        return {"mode": "midseason", "years": 0, "epoch": edge,
                "start": base_start, "end": base_end}
    if base_start > edge:
        prev_start = add_years(base_start, -1)
        prev_end = add_years(base_end, -1)
        if prev_start <= edge <= prev_end:
            return {"mode": "midseason", "years": -1, "epoch": edge,
                    "start": prev_start, "end": prev_end}
    years = max(int(edge[:4]) - int(base_start[:4]), 0)
    while add_years(base_start, years) < edge:
        years += 1
    return {"mode": "opening", "years": years, "epoch": edge,
            "start": add_years(base_start, years), "end": add_years(base_end, years)}


def shift_value(value: object, years: int):
    if isinstance(value, dict):
        return {key: shift_value(item, years) for key, item in value.items()}
    if isinstance(value, list):
        return [shift_value(item, years) for item in value]
    if is_iso_date(value):
        return add_years(str(value), years)
    return value


def shift_mismatch(before: object, after: object, years: int) -> bool:
    if isinstance(before, dict):
        if not isinstance(after, dict) or set(before) != set(after):
            return True
        return any(shift_mismatch(before[key], after[key], years) for key in before)
    if isinstance(before, list):
        if not isinstance(after, list) or len(before) != len(after):
            return True
        return any(shift_mismatch(a, b, years) for a, b in zip(before, after))
    if is_iso_date(before):
        return after != add_years(str(before), years)
    return before != after


def season_start_problems(case: dict) -> list[str]:
    tag = "C-SETUP-04"
    calendar = int(case.get("calendar_year_tiers", case.get("south_tiers", 0)) or 0)
    split = int(case.get("split_year_tiers", case.get("europe_tiers", 0)) or 0)
    expected = "south_america" if calendar > split else "europe"
    if case.get("override"):
        return []
    start = case.get("start")
    if start is not None and str(start) != expected:
        return [f"{tag}: default start {start} should be {expected} "
                f"(calendar-year {calendar}, split-year {split})"]
    return []


def alignment_problems(cases: list) -> list[str]:
    tag = "C-SETUP-16"
    problems: list[str] = []
    for case in cases:
        if not isinstance(case, dict):
            continue
        start = str(case.get("start", ""))
        rules = case.get("rules") if isinstance(case.get("rules"), dict) else {}
        expect = case.get("expect") if isinstance(case.get("expect"), dict) else {}
        info = classify_rules(rules, start)
        for key in ("mode", "years", "start", "end"):
            if info.get(key) != expect.get(key):
                problems.append(
                    f"{tag}: {start} classified {key}={info.get(key)} not {expect.get(key)}")
        if info["mode"] == "opening" and info["start"] and info["start"] < info["epoch"]:
            problems.append(
                f"{tag}: an opening competition starts on {info['start']} before {info['epoch']}")
        years = int(info["years"])
        if years != 0:
            shifted = shift_value(rules, years)
            if shift_mismatch(rules, shifted, years):
                problems.append(f"{tag}: a date-bearing field did not shift by {years} years")
    return problems


def seed_competitions() -> list[dict]:
    if not SEED_PATH.is_file():
        return []
    out: list[dict] = []
    with sqlite3.connect(f"file:{SEED_PATH}?mode=ro", uri=True) as db:
        for cid, country, raw in db.execute("SELECT id, country, rules FROM competition;"):
            try:
                parsed = json.loads(raw or "{}")
            except json.JSONDecodeError:
                parsed = {}
            out.append({"id": str(cid), "country": str(country or ""),
                        "rules": parsed if isinstance(parsed, dict) else {}})
    return out


def seed_alignment_problems(competitions: list[dict]) -> list[str]:
    tag = "C-SETUP-16"
    problems: list[str] = []
    for row in competitions:
        for start in ("europe", "south_america"):
            info = classify_rules(row["rules"], start)
            if info["mode"] == "opening" and info["start"] and info["start"] < info["epoch"]:
                problems.append(
                    f"{tag}: {row['id']} opens on {info['start']} before {info['epoch']}")
            years = int(info["years"])
            if years != 0:
                shifted = shift_value(row["rules"], years)
                if shift_mismatch(row["rules"], shifted, years):
                    problems.append(f"{tag}: {row['id']} lost a date field at offset {years}")
    return problems


TOKEN_ORDER = ["EUROPE", "SOUTH AMERICA", "AUS", "JPN", "KOR", "NORDICS"]
CALENDAR_CYCLES = {"south_america", "korea", "norway", "sweden"}
CALENDAR_LEAGUES = {"ELS", "OBO", "ASV", "SUP"}
CYCLES = {"europe", "south_america", "norway", "sweden", "australia", "korea"}
REGION_CYCLES = {"europe": "europe", "south_america": "south_america",
                 "asia_oceania": "australia"}


def seed_cycle(row: dict) -> str:
    rules = row["rules"]
    explicit = rules.get("cycle")
    if explicit in CYCLES:
        return str(explicit)
    if rules.get("confederation") == "CONMEBOL":
        return "south_america"
    country = row["country"]
    if country == "South America":
        return "south_america"
    if country in ("Norway", "Sweden"):
        kind = str(rules.get("kind", "league"))
        if kind == "league" or row["id"] in CALENDAR_LEAGUES:
            return "norway" if country == "Norway" else "sweden"
        return "europe"
    if country:
        for record in regions():
            if country in record.get("countries", []):
                cycle = str(record.get("cycle", record.get("id", "")))
                if cycle in CYCLES:
                    return cycle
    return "europe"


def note_token(row: dict) -> str:
    if row["country"] == "Japan":
        return "JPN"
    cycle = seed_cycle(row)
    if cycle == "south_america":
        return "SOUTH AMERICA"
    if cycle == "korea":
        return "KOR"
    if cycle in ("norway", "sweden"):
        return "NORDICS"
    if cycle == "australia":
        return "AUS"
    return "EUROPE"


def note_text(start: str, competitions: list) -> str:
    if start not in ("europe", "south_america") or not competitions:
        return ""
    rows = {row["id"]: row for row in seed_competitions()}
    token_labels: dict[str, str] = {}
    for cid in competitions:
        row = rows.get(str(cid))
        if row is None:
            continue
        info = classify_rules(row["rules"], start)
        if info["mode"] != "midseason" or not info["start"]:
            continue
        token = note_token(row)
        label = (str(int(info["start"][:4])) if int(info["years"]) == 0
                 else f"{int(info['start'][:4])}–{(int(info['start'][:4]) + 1) % 100:02d}")
        if token not in token_labels:
            token_labels[token] = label
    order = sorted(token_labels, key=TOKEN_ORDER.index)
    groups: dict[str, list[str]] = {}
    group_order: list[str] = []
    for token in order:
        label = token_labels[token]
        if label not in groups:
            groups[label] = []
            group_order.append(label)
        groups[label].append(token)
    parts: list[str] = []
    for label in group_order:
        tokens = groups[label]
        noun = "LANDS" if len(tokens) == 1 else "LAND"
        parts.append(f"{' / '.join(tokens)} {noun} MID-SEASON ({label})")
    return " · ".join(parts)


def note_problems(cases: list) -> list[str]:
    tag = "C-SETUP-17"
    problems: list[str] = []
    for case in cases:
        if not isinstance(case, dict):
            continue
        start = str(case.get("start", ""))
        comps = case.get("competitions") if isinstance(case.get("competitions"), list) else []
        got = note_text(start, comps)
        expected = str(case.get("expect", ""))
        if got != expected:
            problems.append(f'{tag}: {start} note read "{got}", expected "{expected}"')
    return problems


def catchup_problems(cases: list) -> list[str]:
    tag = "C-SETUP-18"
    problems: list[str] = []
    for case in cases:
        if not isinstance(case, dict):
            continue
        opening = str(case.get("opening_date", ""))
        for fx in case.get("fixtures", []) or []:
            if not isinstance(fx, dict):
                continue
            kickoff = str(fx.get("kickoff", ""))
            played = str(fx.get("status", "")) == "played"
            summary = bool(fx.get("summary_only", False))
            if not played and opening and kickoff and kickoff < opening:
                problems.append(f"{tag}: an unplayed fixture {fx.get('id', '')} starts before opening date")
            if bool(fx.get("midseason", False)) and opening and kickoff < opening and not (played and summary):
                problems.append(f"{tag}: a mid-season fixture {fx.get('id', '')} before opening date is not played summary-only")
            if played and summary:
                if not opening or kickoff >= opening:
                    problems.append(f"{tag}: a summary-only fixture {fx.get('id', '')} is not before opening date")
                if int(fx.get("events", 0)) > 0:
                    problems.append(f"{tag}: a summary-only fixture {fx.get('id', '')} carries match events")
                if int(fx.get("clips", 0)) > 0:
                    problems.append(f"{tag}: a summary-only fixture {fx.get('id', '')} carries goal highlights")
        for table in case.get("tables", []) or []:
            if not isinstance(table, dict):
                continue
            for key in ("played", "won", "drawn", "lost", "gf", "ga", "points"):
                if f"expected_{key}" not in table:
                    continue
                if int(table.get(key, 0)) != int(table.get(f"expected_{key}", 0)):
                    problems.append(f"{tag}: league table row {table.get('club_id', '')}/{table.get('competition_id', '')} has {key} {table.get(key, 0)} not {table.get(f'expected_{key}', 0)}")
        for tie in case.get("ties", []) or []:
            if not isinstance(tie, dict):
                continue
            round_date = str(tie.get("round_date", ""))
            if not opening or not round_date or round_date >= opening:
                continue
            if str(tie.get("winner_club_id", "")) == "":
                problems.append(f"{tag}: cup tie {tie.get('competition_id', '')} {tie.get('round_id', '')} is unsettled before opening date")
            if bool(tie.get("drawn", True)) and int(tie.get("ties", 1)) <= 0:
                problems.append(f"{tag}: drawn round {tie.get('competition_id', '')} {tie.get('round_id', '')} before opening date has no ties")
        for stat in case.get("stats", []) or []:
            if not isinstance(stat, dict):
                continue
            goals = int(stat.get("goals", 0))
            summary_goals = int(stat.get("summary_goals", 0))
            if "expected_goals" in stat and goals != int(stat.get("expected_goals", 0)):
                problems.append(f"{tag}: player stat {stat.get('player_id', '')} goals drifted")
            if "expected_summary" in stat and summary_goals != int(stat.get("expected_summary", 0)):
                problems.append(f"{tag}: player stat {stat.get('player_id', '')} summary goals drifted")
            if summary_goals > goals:
                problems.append(f"{tag}: player stat {stat.get('player_id', '')} summary goals exceed goals")
        if "forms_max" in case and int(case.get("forms_max", 0)) > 5:
            problems.append(f"{tag}: a player holds too many form rows")
        if "deterministic" in case and not bool(case.get("deterministic")):
            problems.append(f"{tag}: catch-up results changed under another frame slice budget")
    return problems


def canonical_roles() -> list[str]:
    found = ROLES_RE.search(FORMATIONS_PATH.read_text(encoding="utf-8"))
    return re.findall(r'"([A-Z]+)"', found.group(1)) if found else []


def whole_in(value: object, low: int, high: int) -> bool:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return False
    return float(value).is_integer() and low <= int(value) <= high


def finance_problems(raw: object, label: str = "finance_overrides") -> list[str]:
    if raw is None:
        return []
    if not isinstance(raw, dict):
        return [f"{label}: must be an object"]
    problems: list[str] = []
    for key in FINANCE_KEYS:
        value = raw.get(key)
        if value is None:
            continue
        low = 1 if key == "reputation" else 0
        high = 99 if key == "reputation" else 1000000000000
        if not whole_in(value, low, high):
            problems.append(f"{label}.{key}: must be empty or a whole number {low} to {high}")
    return problems


def custom_club_problems(doc: object, stem: str) -> list[str]:
    tag = "C-SETUP-06"
    if not isinstance(doc, dict):
        return [f"{tag}: {stem} is not a JSON object"]
    if doc.get("format") != CLUB_FORMAT:
        return [f"{tag}: {stem} has the wrong format"]
    if not whole_in(doc.get("version"), 1, CLUB_VERSION):
        return [f"{tag}: {stem} has an unsupported version"]
    club_id = str(doc.get("id", ""))
    if not UUID_RE.match(club_id) or club_id != stem:
        return [f"{tag}: {stem} id {club_id} is not a UUID v4 matching the file name"]
    players = doc.get("players")
    if not isinstance(players, list):
        return [f"{tag}: {stem} has no players"]
    problems: list[str] = []
    version = int(doc.get("version", 1))
    if version >= 2 and "finance_overrides" in doc:
        problems.append(f"{tag}: {stem} carries finance_overrides on a version 2 club")
    elif version == 1 and "finance_overrides" in doc:
        problems.extend(f"{tag}: {line}" for line in finance_problems(doc.get("finance_overrides")))
    colours = doc.get("colours")
    if not isinstance(colours, dict):
        problems.append(f"{tag}: {stem} has no colours")
    elif "away_kits" in colours:
        problems.extend(f"{tag}: {line}" for line in away_kits_problems(colours["away_kits"]))
    if not 18 <= len(players) <= 35:
        problems.append(f"{tag}: {stem} has {len(players)} players")
    roles = canonical_roles()
    subs_keys = json.loads(RATINGS_PATH.read_text(encoding="utf-8")).get("sub_stats", [])
    numbers: set[int] = set()
    keepers = 0
    for index, player in enumerate(players):
        label = f"{stem} players[{index}]"
        if not isinstance(player, dict):
            problems.append(f"{tag}: {label} is not an object")
            continue
        name = player.get("name")
        if not isinstance(name, str):
            problems.append(f"{tag}: {label}.name: must be text")
        elif not name.strip():
            problems.append(f"{tag}: {label}.name: must not be empty")
        elif len(name.strip()) > MAX_PLAYER_NAME:
            problems.append(f"{tag}: {label}.name: must be at most {MAX_PLAYER_NAME} characters")
        if "full_name" in player:
            full_name = player.get("full_name")
            if not isinstance(full_name, str):
                problems.append(f"{tag}: {label}.full_name: must be text")
            elif not full_name.strip():
                problems.append(f"{tag}: {label}.full_name: must not be empty")
            elif len(full_name.strip()) > MAX_PLAYER_FULL_NAME:
                problems.append(
                    f"{tag}: {label}.full_name: must be at most {MAX_PLAYER_FULL_NAME} characters")
        number = player.get("number")
        if not whole_in(number, 1, 99) or int(number) in numbers:
            problems.append(f"{tag}: {label} shirt number {number} is invalid or repeated")
        else:
            numbers.add(int(number))
        keepers += 1 if player.get("role") == "GK" else 0
        if player.get("role") not in roles:
            problems.append(f"{tag}: {label} role {player.get('role')} is not canonical")
        if not whole_in(player.get("age"), 16, 42):
            problems.append(f"{tag}: {label} age is out of range")
        if not whole_in(player.get("height"), 160, 210):
            problems.append(f"{tag}: {label} height is out of range")
        subs = player.get("subs") or {}
        if any(not whole_in(subs.get(key), 1, 99) for key in subs_keys):
            problems.append(f"{tag}: {label} has a sub-stat outside 1..99")
    if keepers < 2:
        problems.append(f"{tag}: {stem} has {keepers} goalkeeper(s)")
    return problems


def away_kits_problems(raw: object) -> list[str]:
    if not isinstance(raw, list):
        return ["colours.away_kits: must be a list"]
    if len(raw) > 3:
        return ["colours.away_kits: must have 0 to 3 kits"]
    problems: list[str] = []
    for index, kit in enumerate(raw):
        if not isinstance(kit, dict):
            problems.append(f"colours.away_kits[{index}]: must be an object")
            continue
        for key in ("shirt", "shorts"):
            value = kit.get(key)
            if not isinstance(value, str) or not HEX_RE.match(value):
                problems.append(
                    f"colours.away_kits[{index}].{key}: must be a hex colour like #c8102e")
        if "pattern" in kit and kit.get("pattern") not in AWAY_PATTERNS:
            problems.append(
                f"colours.away_kits[{index}].pattern: must be one of {', '.join(AWAY_PATTERNS)}")
    return problems


def patched(doc: dict, patch: list) -> dict:
    out = json.loads(json.dumps(doc))
    for step in patch:
        path = list(step.get("path", []))
        target = out
        for key in path[:-1]:
            target = target[key]
        if step.get("delete"):
            del target[path[-1]]
        else:
            target[path[-1]] = step.get("value")
    return out


def seeded_capacity(path: Path = SEED_PATH) -> tuple[int, int]:
    if not path.is_file():
        return (0, 0)
    with sqlite3.connect(f"file:{path}?mode=ro", uri=True) as db:
        low, high = db.execute("SELECT MIN(capacity), MAX(capacity) FROM club WHERE stub = 0;").fetchone()
    return (int(low or 0), int(high or 0))


def stature_problems(levels: list, span: tuple[int, int],
                     document: dict | None = None) -> list[str]:
    tag = "C-SETUP-07"
    problems: list[str] = []
    if isinstance(document, dict) and "preview" in document:
        problems.append(f"{tag}: custom_club_statures.json carries a hardcoded preview block")
    last_grade = 0
    last_strength = 0
    for level in levels:
        name = str(level.get("id", ""))
        seats = float(level.get("capacity", 0)) * float(level.get("revenue_scale", 1.0))
        if not span[0] <= seats <= span[1]:
            problems.append(f"{tag}: {name} earns like {seats:.0f} seats, outside {span}")
        grade = level.get("academy")
        if not whole_in(grade, 1, 5) or int(grade) < last_grade:
            problems.append(f"{tag}: {name} academy default {grade} is invalid or drops")
        else:
            last_grade = int(grade)
        strength = level.get("strength")
        if not whole_in(strength, 45, 92):
            problems.append(f"{tag}: {name} strength is outside 45..92")
            continue
        if int(strength) < last_strength:
            problems.append(f"{tag}: {name} strength default drops below the level before it")
        else:
            last_strength = int(strength)
    return problems


def placement_problems(case: dict) -> list[str]:
    tag = "C-SETUP-08"
    clubs = {str(club.get("id", "")): club for club in case.get("clubs", [])}
    actives = case.get("actives", [])
    fast = [str(x) for x in case.get("fast", [])]
    customs = case.get("customs", [])
    problems: list[str] = []
    slots: set[str] = set()
    used: set[str] = set()
    for entry in case.get("placements", []):
        slot = str(entry.get("slot_id", ""))
        custom = str(entry.get("custom_club_id", ""))
        if slot in slots:
            problems.append(f"{tag}: slot {slot} is replaced twice")
        if custom in used:
            problems.append(f"{tag}: custom club {custom} is placed twice")
        slots.add(slot)
        used.add(custom)
        if custom not in customs:
            problems.append(f"{tag}: custom club {custom} is not valid")
        for line in finance_problems(entry.get("finance_overrides")):
            problems.append(f"{tag}: slot {slot} {line}")
        club = clubs.get(slot)
        if club is None:
            problems.append(f"{tag}: slot {slot} is not a club in this save")
            continue
        if int(club.get("stub", 0)) != 0:
            problems.append(f"{tag}: slot {slot} is a cup or continental stub")
            continue
        cid = str(club.get("competition_id", ""))
        if cid in fast:
            problems.append(
                f"{tag}: slot {slot} is in {cid.upper()} (Fast Sim); "
                "custom clubs can only be placed in Full leagues")
        elif cid not in actives:
            problems.append(f"{tag}: slot {slot} is not in an active league")
    if "before" in case and case.get("before") != case.get("after"):
        problems.append(f"{tag}: placement changed a competition's club count")
    return problems


def _detail_lock(cid: str, hosts: dict) -> str:
    if cid.startswith("custom:"):
        return "custom_competition"
    if cid in hosts:
        return "custom_club"
    for chain in chains().values():
        if cid in chain:
            for lower in chain[chain.index(cid) + 1:]:
                if lower in hosts:
                    return "custom_club"
            break
    return ""


def _detail_cascade_on(chosen: list[str], cid: str) -> list[str]:
    out = [str(x) for x in chosen]
    for chain in chains().values():
        if cid in chain:
            for tier in chain[:chain.index(cid) + 1]:
                if tier not in out:
                    out.append(tier)
            return out
    if cid not in out:
        out.append(cid)
    return out


def _detail_cascade_off(chosen: list[str], cid: str) -> list[str]:
    doomed = {cid}
    for chain in chains().values():
        if cid in chain:
            doomed.update(chain[chain.index(cid):])
            break
    return [str(x) for x in chosen if str(x) not in doomed]


def detail_case_problems(case: dict) -> list[str]:
    tag = "C-SETUP-19"
    actives = [str(x) for x in case.get("actives", [])]
    hosts = case.get("hosts", {}) if isinstance(case.get("hosts", {}), dict) else {}
    request = case.get("request", {}) if isinstance(case.get("request", {}), dict) else {}
    result = case.get("result", {}) if isinstance(case.get("result", {}), dict) else {}
    details = case.get("details", {}) if isinstance(case.get("details", {}), dict) else {}
    pending_before = case.get("pending", {}) \
        if isinstance(case.get("pending", {}), dict) else {}
    table = chains()

    def stored(cid: str) -> str:
        return "fast" if str(details.get(cid, "full")) == "fast" else "full"

    def pending_value(cid: str) -> str:
        value = str(pending_before.get(cid, ""))
        return value if value in ("full", "fast") else ""

    def effective(cid: str) -> str:
        value = pending_value(cid)
        return value if value else stored(cid)

    def base() -> dict[str, str]:
        return {cid: effective(cid) for cid in actives}

    def verdict(desired: dict[str, str]) -> str:
        full_count = 0
        for cid in actives:
            target = str(desired.get(cid, effective(cid)))
            if target == "full":
                full_count += 1
                continue
            locked = _detail_lock(cid, hosts)
            if locked:
                return locked
        return "last_full_league" if full_count == 0 else ""

    def settle(code: str, desired: dict[str, str] | None = None) -> tuple[str, dict[str, str]]:
        if code:
            return code, dict(pending_before)
        out: dict[str, str] = {}
        for cid in actives:
            target = str((desired or {}).get(cid, effective(cid)))
            out[cid] = target if target != stored(cid) else ""
        return "", out

    kind = str(request.get("kind", ""))
    code = "bad_request"
    want_pending: dict[str, str] = dict(pending_before)
    if kind == "nation_floor":
        country = str(request.get("country", ""))
        floor_id = str(request.get("floor_id", ""))
        chain = [cid for cid in table.get(country, []) if cid in actives]
        if not chain:
            code, want_pending = settle("unknown_country")
        elif floor_id != "" and floor_id not in chain:
            code, want_pending = settle("invalid_floor")
        else:
            floor_index = -1 if floor_id == "" else chain.index(floor_id)
            desired = base()
            for i, cid in enumerate(chain):
                desired[cid] = "full" if i <= floor_index else "fast"
            code, want_pending = settle(verdict(desired), desired)
    elif kind == "competition":
        cid = str(request.get("competition_id", ""))
        detail = str(request.get("detail", ""))
        if detail not in ("full", "fast"):
            code, want_pending = settle("invalid_detail")
        elif cid not in actives:
            code, want_pending = settle("unknown_competition")
        else:
            full = [c for c in actives if effective(c) == "full"]
            next_full = _detail_cascade_on(full, cid) if detail == "full" \
                else _detail_cascade_off(full, cid)
            desired = {c: ("full" if c in next_full else "fast") for c in actives}
            code, want_pending = settle(verdict(desired), desired)
    elif kind == "cancel_nation":
        country = str(request.get("country", ""))
        ids = [cid for cid in actives if cid in table.get(country, [])]
        if not ids:
            code, want_pending = settle("unknown_country")
        else:
            desired = base()
            for cid in ids:
                desired[cid] = stored(cid)
            code, want_pending = settle(verdict(desired), desired)
    elif kind == "cancel_competition":
        cid = str(request.get("competition_id", ""))
        if cid not in actives:
            code, want_pending = settle("unknown_competition")
        else:
            desired = base()
            desired[cid] = stored(cid)
            code, want_pending = settle(verdict(desired), desired)
    elif kind == "cancel_all":
        desired = {cid: stored(cid) for cid in actives}
        code, want_pending = settle(verdict(desired), desired)
    else:
        code, want_pending = settle("bad_request")

    problems: list[str] = []
    okay = code == ""
    if bool(result.get("ok", False)) != okay:
        problems.append(f"{tag}: request verdict is {bool(result.get('ok', False))} "
                        f"but should be {okay}")
    if str(result.get("code", "")) != code:
        problems.append(f"{tag}: request code {result.get('code', '')} should be {code}")
    if not okay and str(result.get("reason", "")) == "":
        problems.append(f"{tag}: a refused transition carries no plain-English reason")
    after_doc = case.get("after", {}) if isinstance(case.get("after", {}), dict) else {}
    after_raw = after_doc.get("pending", {}) \
        if isinstance(after_doc.get("pending", {}), dict) else {}
    after = {str(k): str(v) for k, v in after_raw.items()}
    for cid in actives:
        got = after.get(cid, "")
        want = want_pending.get(cid, "")
        if got != want:
            problems.append(f"{tag}: {cid} pending detail should be '{want}' but is '{got}'")
        if got and got == stored(cid):
            problems.append(f"{tag}: no-op target for {cid} "
                            "was not normalized to an empty pending value")
    for key, value in after.items():
        if value and key not in actives:
            problems.append(f"{tag}: {key} is not an active league "
                            "but carries a pending detail")
    full_count = 0
    effective_after: dict[str, str] = {}
    for cid in actives:
        value = after.get(cid, "")
        if value and value not in ("full", "fast"):
            problems.append(f"{tag}: {cid} has an invalid pending detail '{value}'")
        chosen = value if value in ("full", "fast") else stored(cid)
        effective_after[cid] = chosen
        if chosen == "full":
            full_count += 1
        elif _detail_lock(cid, hosts):
            problems.append(f"{tag}: {cid} must stay Full but its effective detail is Fast")
    if full_count == 0:
        problems.append(f"{tag}: no league stays in Full Simulation across the save")
    seen: set[str] = set()
    for cid in actives:
        country = next((name for name, chain in table.items() if cid in chain), "")
        if not country or country in seen:
            continue
        seen.add(country)
        saw_fast = False
        for tier in table.get(country, []):
            if tier not in actives:
                continue
            if effective_after.get(tier) == "fast":
                saw_fast = True
            elif saw_fast:
                problems.append(f"{tag}: {tier} stays Full below a Fast tier in {country}; "
                                "the nation floor close-up is broken")
    return problems


def excision_problems(state: dict) -> list[str]:
    tag = "C-SETUP-09"
    present = {str(pid) for pid in state.get("present", [])}
    problems = [f"{tag}: replaced player {pid} remains"
                for pid in state.get("removed", []) if str(pid) in present]
    slots = state.get("slots", {})
    seats = state.get("seats", {})
    for slot, manager in slots.items():
        if seats.get(slot) != manager:
            problems.append(f"{tag}: {slot} is not seated by its custom manager")
    for slot, manager in state.get("ties", []):
        if slot in slots and manager != slots[slot]:
            problems.append(f"{tag}: {slot} still ties manager {manager}")
    return problems


BANNED_TABLES = (
    "season_stat",
    "career_stat",
    "table_row",
    "fixture",
    "sim_player_stat",
    "sim_club_stat",
)
BANNED_META = ("snapshot_date", "source", "ratings_source")


def save_isolation_problems(state: dict) -> list[str]:
    tag = "C-SETUP-12"
    problems: list[str] = []
    for table in state.get("tables", []):
        if str(table) in BANNED_TABLES:
            problems.append(f"{tag}: the save still holds {table}")
    for key in state.get("meta", []):
        if str(key) in BANNED_META:
            problems.append(f"{tag}: the save still keeps metadata key {key}")
    return problems


def valuation_case_problems(case: dict) -> list[str]:
    tag = "C-SETUP-12"
    stats = case.get("stats") if isinstance(case.get("stats"), dict) else {}
    matches = int(stats.get("matches", stats.get("apps", 0)))
    problems: list[str] = []
    if case.get("bound", True) and "sim_apps" in case and matches != int(case["sim_apps"]):
        problems.append(
            f"{tag}: valuation form reads {matches} matches for {case['sim_apps']} "
            "simulated appearances")
    return problems


def load_problems(cases: list) -> list[str]:
    """C-SETUP-10 club loads and C-SETUP-14 custom competition loads."""
    tag = "C-SETUP-10"
    problems: list[str] = []
    for case in cases:
        entry = case.get("entry", {})
        if "custom_competition_id" in entry or case.get("kind") == "competition":
            problems.extend(competition_load_problems([case]))
            continue
        read = case.get("read", {})
        club = read.get("club") if isinstance(read.get("club"), dict) else {}
        name = str(entry.get("club_name", ""))
        want = "clean"
        if not read.get("ok") or club.get("id") != entry.get("custom_club_id"):
            want = "blocked"
        elif read.get("fingerprint") != entry.get("fingerprint"):
            want = "drift"
        if case.get("verdict") != want:
            problems.append(f"{tag}: {name} loaded as {case.get('verdict')}, should be {want}")
        if case.get("mutated"):
            problems.append(f"{tag}: loading {name} changed the save")
        if want == "blocked" and name not in str(case.get("message", "")):
            problems.append(f"{tag}: the blocked load does not name {name}")
    return problems


def competition_load_problems(cases: list) -> list[str]:
    tag = "C-SETUP-14"
    problems: list[str] = []
    for case in cases:
        entry = case.get("entry", {})
        read = case.get("read", {})
        comp = read.get("competition") if isinstance(read.get("competition"), dict) else {}
        name = str(entry.get("competition_name", ""))
        want = "clean"
        if not read.get("ok") or comp.get("id") != entry.get("custom_competition_id"):
            want = "blocked"
        elif read.get("fingerprint") != entry.get("fingerprint"):
            want = "drift"
        if case.get("verdict") != want:
            problems.append(
                f"{tag}: {name} loaded as {case.get('verdict')}, should be {want}")
        if case.get("mutated"):
            problems.append(f"{tag}: loading {name} changed the save")
        if want == "blocked" and name not in str(case.get("message", "")):
            problems.append(f"{tag}: the blocked load does not name {name}")
    return problems


def _resolved_chains(links: list) -> dict[str, list[str]]:
    table = {country: list(ids) for country, ids in chains().items()}
    active = set()
    parent_of: dict[str, str] = {}
    attach: list[dict] = []
    replaced: set[str] = set()
    for link in links:
        if not isinstance(link, dict):
            continue
        cid = str(link.get("competition_id", ""))
        active.add(cid)
        mode = str(link.get("mode", ""))
        if mode == "replace_tier":
            target = str(link.get("replaces", ""))
            replaced.add(target)
            for ids in table.values():
                if target in ids:
                    ids[ids.index(target)] = cid
        elif mode == "attach_below":
            parent_of[cid] = str(link.get("parent", ""))
            attach.append(link)
        elif mode == "standalone":
            table[cid] = [cid]
            parent_of[cid] = ""
    while attach:
        progress = False
        for link in list(attach):
            parent = str(link.get("parent", ""))
            found = None
            for ids in table.values():
                if parent in ids:
                    found = ids
                    break
            if found is None:
                continue
            attach.remove(link)
            progress = True
            if found and found[-1] == parent:
                found.append(str(link.get("competition_id", "")))
        if not progress:
            break
    return table, parent_of, replaced, active


def dynamic_install_problems(case: dict) -> list[str]:
    tag = "C-SETUP-13"
    problems: list[str] = []
    links = case.get("links") if isinstance(case.get("links"), list) else []
    attach: dict[str, str] = {}
    replace: dict[str, str] = {}
    for link in links:
        if not isinstance(link, dict):
            continue
        cid = str(link.get("competition_id", ""))
        mode = str(link.get("mode", ""))
        if mode == "replace_tier":
            target = str(link.get("replaces", ""))
            if target in replace and replace[target] != cid:
                problems.append(
                    f"{tag}: {replace[target]} and {cid} both replace {target}")
            replace[target] = cid
        elif mode == "attach_below":
            parent = str(link.get("parent", ""))
            if parent in attach and attach[parent] != cid:
                problems.append(
                    f"{tag}: {attach[parent]} and {cid} both attach below {parent}")
            attach[parent] = cid
    for parent, cid in attach.items():
        if parent in replace:
            problems.append(
                f"{tag}: {cid} attaches below {parent} but {replace[parent]} replaces it")
    for cid in [str(link.get("competition_id", "")) for link in links
                if isinstance(link, dict)]:
        parent = next((str(link.get("parent", "")) for link in links
                       if isinstance(link, dict)
                       and str(link.get("competition_id", "")) == cid), "")
        seen = {cid}
        cursor = parent
        while cursor:
            if cursor in seen:
                problems.append(f"{tag}: the custom pyramid loops through {cursor}")
                break
            seen.add(cursor)
            cursor = next((str(link.get("parent", "")) for link in links
                           if isinstance(link, dict)
                           and str(link.get("competition_id", "")) == cursor), "")
    table, _parents, _replaced, _active = _resolved_chains(links)
    active = set(str(x) for x in (case.get("shipped") or [])) | set(
        str(link.get("competition_id", "")) for link in links if isinstance(link, dict))
    rules = case.get("rules") if isinstance(case.get("rules"), dict) else {}
    for ids in table.values():
        for top, bottom in zip(ids, ids[1:]):
            if top not in active or bottom not in active:
                continue
            if not (top.startswith("custom:") or bottom.startswith("custom:")):
                continue
            up = int((rules.get(bottom) or {}).get("promotion_places", 0))
            down = int((rules.get(top) or {}).get("relegation_places", 0))
            if up != down:
                problems.append(
                    f"{tag}: {bottom} promotes {up} but {top} relegates {down}")
    claims: dict[str, str] = {}
    for row in case.get("clubs") or []:
        if not isinstance(row, dict) or str(row.get("mode", "claim")) != "claim":
            continue
        club_id = str(row.get("club_id", ""))
        cid = str(row.get("competition_id", ""))
        if club_id in claims:
            problems.append(
                f"{tag}: {club_id} is claimed by {claims[club_id]} and {cid}")
        claims[club_id] = cid
    used: dict[str, str] = {}
    for row in case.get("custom_clubs") or []:
        if not isinstance(row, dict):
            continue
        club_id = str(row.get("custom_club_id", ""))
        if not club_id:
            continue
        if club_id in used:
            problems.append(f"{tag}: custom club {club_id} is used twice")
        used[club_id] = str(row.get("competition_id", ""))
    for row in case.get("placements") or []:
        if not isinstance(row, dict):
            continue
        club_id = str(row.get("custom_club_id", ""))
        if not club_id:
            continue
        if club_id in used:
            problems.append(
                f"{tag}: custom club {club_id} is used by {used[club_id]} and a placement")
        used[club_id] = "a placement"
    rollover = case.get("rollover") if isinstance(case.get("rollover"), dict) else {}
    before = rollover.get("before") if isinstance(rollover.get("before"), dict) else {}
    after = rollover.get("after") if isinstance(rollover.get("after"), dict) else {}
    for cid, count in before.items():
        if cid not in after:
            problems.append(f"{tag}: {cid} left the active world at rollover")
        elif int(after[cid]) != int(count):
            problems.append(
                f"{tag}: {cid} changed from {count} to {after[cid]} clubs at rollover")
    for cid in after:
        if cid not in before:
            problems.append(f"{tag}: {cid} entered the active world at rollover")
    return problems


def mirror_ratings() -> dict:
    if "ratings" not in _MIRROR_CACHE:
        _MIRROR_CACHE["ratings"] = json.loads(RATINGS_PATH.read_text(encoding="utf-8"))
    return _MIRROR_CACHE["ratings"]


def mirror_youth() -> dict:
    if "youth" not in _MIRROR_CACHE:
        _MIRROR_CACHE["youth"] = json.loads(NAMES_PATH.read_text(encoding="utf-8"))
    return _MIRROR_CACHE["youth"]


def mirror_nationalities() -> tuple[dict, dict]:
    if "nations" not in _MIRROR_CACHE:
        rows = json.loads(NATIONS_PATH.read_text(encoding="utf-8")).get("rows", [])
        by_name = {str(row.get("name", "")).lower(): row for row in rows if isinstance(row, dict)}
        for alias, target in NATION_ALIASES.items():
            if target in by_name:
                by_name[alias] = by_name[target]
        by_code = {str(row.get("code", "")).lower(): row for row in rows
                   if isinstance(row, dict) and row.get("code")}
        _MIRROR_CACHE["nations"] = (by_name, by_code)
    return _MIRROR_CACHE["nations"]


def mirror_nation_row(nationality: object) -> dict:
    by_name, by_code = mirror_nationalities()
    key = str(nationality or "").strip().lower()
    if not key:
        return {}
    return by_name.get(key) or by_code.get(key) or {}


def mirror_known_nation(nationality: object) -> bool:
    return bool(str(nationality or "").strip()) and bool(mirror_nation_row(nationality))


def mirror_name_pool(nationality: str) -> dict:
    youth = mirror_youth()
    if not youth:
        return {}
    key = str(nationality or "").strip()
    if key in youth:
        return youth[key]
    lowered = key.lower()
    for name, pool in youth.items():
        if str(name).lower() == lowered:
            return pool
    display = str(mirror_nation_row(key).get("name", ""))
    if display and display in youth:
        return youth[display]
    for code in (str(mirror_nation_row(key).get("code", "")), key.upper()):
        if not code:
            continue
        for _name, pool in youth.items():
            if isinstance(pool, dict) and code in [str(c) for c in pool.get("codes", [])]:
                return pool
    return youth.get("Default", {})


def mirror_profile_of(pool: dict) -> str:
    value = str(pool.get("profile", ""))
    return value if value in PROFILES else PROFILE_WESTERN


def mirror_tidy(text: str) -> str:
    return " ".join(str(text).strip().split())


def _western_valid(name: str, full_name: str, firsts: set, lasts: set) -> bool:
    for first in firsts:
        lead = first + " "
        if not full_name.startswith(lead):
            continue
        last = full_name[len(lead):]
        if last in lasts and name == f"{first[:1]}. {last}":
            return True
    return False


def _family_first_valid(name: str, full_name: str, firsts: set, lasts: set) -> bool:
    for last in lasts:
        lead = last + " "
        if not full_name.startswith(lead):
            continue
        given = full_name[len(lead):]
        if given in firsts and name == f"{last[:1]}. {given}":
            return True
    return False


def _hispanic_valid(name: str, full_name: str, firsts: set, lasts: set,
                    dual_share: float) -> bool:
    for first in firsts:
        lead = first + " "
        if not full_name.startswith(lead):
            continue
        rest = full_name[len(lead):]
        initial = first[:1]
        if dual_share < 1.0 and rest in lasts and name == f"{initial}. {rest}":
            return True
        if dual_share <= 0.0:
            continue
        for paternal in lasts:
            if not rest.startswith(paternal + " "):
                continue
            maternal = rest[len(paternal) + 1:]
            if maternal in lasts and maternal != paternal \
                    and name == f"{initial}. {paternal}":
                return True
    return False


def _lusophone_valid(name: str, full_name: str, firsts: set, lasts: set, pool: dict) -> bool:
    two_word_share = float(pool.get("two_word_share", 0.0))
    for first in firsts:
        lead = first + " "
        if not full_name.startswith(lead):
            continue
        rest = full_name[len(lead):]
        initial = first[:1]
        for surname in lasts:
            if not rest.startswith(surname + " "):
                continue
            second = rest[len(surname) + 1:]
            if second not in lasts or second == surname:
                continue
            if name == f"{initial}. {second}":
                return True
            if two_word_share > 0.0 and name == f"{first} {second}":
                return True
    return False


def _dual_surnames_valid(rest: str, lasts: set) -> bool:
    for first in lasts:
        if not rest.startswith(first + " "):
            continue
        second = rest[len(first) + 1:]
        if second in lasts and second != first:
            return True
    return False


def _mononym_surnames_valid(rest: str, lasts: set, profile: str, pool: dict) -> bool:
    if profile == PROFILE_LUSOPHONE:
        return _dual_surnames_valid(rest, lasts)
    if profile == PROFILE_HISPANIC:
        dual_share = float(pool.get("dual_share", 1.0))
        if dual_share < 1.0 and rest in lasts:
            return True
        return dual_share > 0.0 and _dual_surnames_valid(rest, lasts)
    if rest in lasts:
        return True
    return _dual_surnames_valid(rest, lasts)


def _mononym_pair_valid(name: str, full_name: str, pool: dict, profile: str,
                        firsts: set, lasts: set) -> bool:
    if float(pool.get("mononym_share", 0.0)) <= 0.0:
        return False
    mononyms = pool.get("mononyms", [])
    if not isinstance(mononyms, list):
        return False
    for raw in mononyms:
        if not isinstance(raw, dict):
            continue
        if str(raw.get("name", "")) != name:
            continue
        first = str(raw.get("first", ""))
        if not first or first not in firsts or not full_name.startswith(first + " "):
            continue
        if _mononym_surnames_valid(full_name[len(first) + 1:], lasts, profile, pool):
            return True
    return False


def mirror_pair_valid_for_pool(name: str, full_name: str, nationality: str) -> bool:
    name = str(name or "")
    full_name = str(full_name or "")
    if not name or not full_name:
        return False
    if name != mirror_tidy(name) or full_name != mirror_tidy(full_name):
        return False
    if len(name) > NAME_CAP or len(full_name) > FULL_CAP:
        return False
    pool = mirror_name_pool(nationality)
    profile = mirror_profile_of(pool)
    firsts = {str(value) for value in pool.get("first", []) or []}
    lasts = {str(value) for value in pool.get("last", []) or []}
    if not firsts or not lasts:
        return False
    if _mononym_pair_valid(name, full_name, pool, profile, firsts, lasts):
        return True
    if profile == PROFILE_EAST_FAMILY:
        return _family_first_valid(name, full_name, firsts, lasts)
    if profile == PROFILE_HISPANIC:
        return _hispanic_valid(name, full_name, firsts, lasts,
                               float(pool.get("dual_share", 1.0)))
    if profile == PROFILE_LUSOPHONE:
        return _lusophone_valid(name, full_name, firsts, lasts, pool)
    return _western_valid(name, full_name, firsts, lasts)


def mirror_space_size(nationality: str) -> int:
    pool = mirror_name_pool(nationality)
    firsts = pool.get("first", []) if isinstance(pool.get("first"), list) else []
    lasts = pool.get("last", []) if isinstance(pool.get("last"), list) else []
    if not firsts or not lasts:
        return 0
    first_count, last_count = len(firsts), len(lasts)
    mononyms = pool.get("mononyms", []) if isinstance(pool.get("mononyms"), list) else []
    mononym_count = len(mononyms) if float(pool.get("mononym_share", 0.0)) > 0.0 else 0
    profile = mirror_profile_of(pool)
    single = 0
    dual = 0
    if profile == PROFILE_LUSOPHONE:
        dual = first_count * last_count * max(last_count - 1, 0)
    elif profile == PROFILE_HISPANIC:
        share = float(pool.get("dual_share", 1.0))
        if share < 1.0:
            single = first_count * last_count
        if share > 0.0:
            dual = first_count * last_count * max(last_count - 1, 0)
    else:
        single = first_count * last_count
    extra = 0
    if mononym_count > 0:
        if profile == PROFILE_LUSOPHONE:
            extra = mononym_count * last_count * max(last_count - 1, 0)
        elif profile == PROFILE_HISPANIC:
            share = float(pool.get("dual_share", 1.0))
            if share < 1.0:
                extra += mononym_count * last_count
            if share > 0.0:
                extra += mononym_count * last_count * max(last_count - 1, 0)
        else:
            extra = mononym_count * last_count
    return max(single + dual + extra, 1)


def mirror_resolved_full(player: dict) -> str:
    full = str(player.get("full_name", ""))
    return full if full else str(player.get("name", ""))


def mirror_half_up(value: float) -> int:
    return int(math.floor(value + 0.5))


def mirror_weighted(sub: dict, weights: dict) -> int:
    total = sum(int(sub.get(str(key), 0)) * int(weight) for key, weight in weights.items())
    return mirror_half_up(float(total) / 100.0)


def mirror_position_for(role: str) -> str:
    return str(mirror_ratings().get("role_position", {}).get(role, "CM"))


def mirror_position_spec(role: str) -> dict:
    positions = mirror_ratings().get("positions", {})
    spec = positions.get(mirror_position_for(role), {})
    return spec if spec else positions.get("CM", {})


def mirror_position_weights(role: str) -> dict:
    return mirror_position_spec(role).get("weights", {})


def mirror_overall(sub: dict, role: str, rep: int = 1) -> int:
    spec = mirror_position_spec(role)
    value = float(mirror_weighted(sub, spec.get("weights", {}))) \
        + float(spec.get("slot_bias", 0.0))
    rule = mirror_ratings().get("intl_rep", {})
    if rep >= int(rule.get("from", 4)):
        value += float(rule.get("bonus", 0))
    return max(1, min(99, mirror_half_up(value)))


def mirror_card(sub: dict, role: str, rep: int = 1) -> dict:
    ratings = mirror_ratings()
    face = {str(name): mirror_weighted(sub, weights)
            for name, weights in ratings.get("face", {}).items()}
    gk = {str(pair[0]): int(sub.get(str(pair[1]), 30))
          for pair in ratings.get("keeper_face", [])}
    speed = str(ratings.get("keeper_speed", "pace"))
    gk["spd"] = mirror_weighted(sub, ratings.get("face", {}).get(speed, {}))
    return {"ovr": mirror_overall(sub, role, rep), "face": face, "gk": gk}


def mirror_feasible_interval(subs: dict, role: str, rep: int, locks: dict) -> list[int]:
    low = dict(subs)
    high = dict(subs)
    for key in mirror_ratings().get("sub_stats", []):
        name = str(key)
        if bool((locks or {}).get(name, False)):
            continue
        low[name] = 1
        high[name] = 99
    return [mirror_overall(low, role, rep), mirror_overall(high, role, rep)]


def mirror_lock(value: dict, key: str) -> bool:
    return bool((value or {}).get(key, False))


def mirror_age_from_dob(dob: str) -> int:
    parts = dob.split("-")
    year, month, day = int(parts[0]), int(parts[1]), int(parts[2])
    age = REFERENCE_DATE[0] - year
    if (month, day) > (REFERENCE_DATE[1], REFERENCE_DATE[2]):
        age -= 1
    return age


def mirror_has_lock_keys(value: object) -> bool:
    if isinstance(value, dict):
        for key, item in value.items():
            if str(key) in LOCK_KEYS or mirror_has_lock_keys(item):
                return True
    elif isinstance(value, list):
        return any(mirror_has_lock_keys(item) for item in value)
    return False


def mirror_name_problems(name: str, full_name: str, nationality: str,
                         taken: dict, avoid: dict) -> list[str]:
    if not mirror_pair_valid_for_pool(name, full_name, nationality):
        return ["name or full name is not from the effective nation's pool"]
    problems: list[str] = []
    free_space = mirror_space_size(nationality)
    key_name = name.strip().lower()
    key_full = full_name.strip().lower()
    if (taken.get(key_name) or taken.get(key_full)) and len(taken) < free_space:
        problems.append("name duplicates another squad player while a free pool name exists")
    avoid_name = str(avoid.get("name", "")).strip().lower()
    avoid_full = str(avoid.get("full_name", "")).strip().lower()
    if avoid_name and key_name == avoid_name and key_full == avoid_full \
            and len(taken) < free_space:
        problems.append("name kept the current name while a free different name exists")
    return problems


def mirror_height_band(role: str) -> tuple[int, int]:
    if role == "GK":
        return (185, 198)
    if role in ("RCB", "LCB", "CB"):
        return (181, 195)
    return (168, 188)


def mirror_player_detail(player: dict) -> list[str]:
    problems: list[str] = []
    if not str(player.get("id", "")).strip():
        problems.append("player id is empty")
    if not whole_in(player.get("number"), 1, 99):
        problems.append("shirt number is not 1 to 99")
    if player.get("role") not in canonical_roles():
        problems.append("role is not canonical")
    if not whole_in(player.get("age"), 16, 42):
        problems.append("age is outside 16 to 42")
    dob = str(player.get("date_of_birth", ""))
    try:
        date.fromisoformat(dob)
        real = True
    except ValueError:
        real = False
    if not real:
        problems.append("date of birth is not a real date")
    elif mirror_age_from_dob(dob) != int(player.get("age", -1)):
        problems.append("date of birth is not synced to age on the reference date")
    if not mirror_known_nation(player.get("nationality", "")):
        problems.append("nationality is not known")
    name = str(player.get("name", ""))
    if not name or name != mirror_tidy(name) or len(name) > NAME_CAP:
        problems.append("name is empty, untidy or too long")
    full_name = str(player.get("full_name", ""))
    if not full_name or full_name != mirror_tidy(full_name) or len(full_name) > FULL_CAP:
        problems.append("full name is empty, untidy or too long")
    height = player.get("height")
    if not whole_in(height, 160, 210):
        problems.append("height is outside 160 to 210")
    subs = player.get("subs")
    if not isinstance(subs, dict):
        problems.append("sub-stats are missing")
    else:
        for key in mirror_ratings().get("sub_stats", []):
            if not whole_in(subs.get(str(key)), 1, 99):
                problems.append(f"sub-stat {key} is outside 1 to 99")
    return problems


def mirror_squad_problems(squad: list) -> list[str]:
    problems: list[str] = []
    if not 18 <= len(squad) <= 35:
        problems.append(f"squad: need 18 to 35 players (found {len(squad)})")
    ids: set = set()
    numbers: set = set()
    keepers = 0
    for index, raw in enumerate(squad):
        if not isinstance(raw, dict):
            problems.append(f"squad: players[{index}] is not an object")
            continue
        player_id = str(raw.get("id", ""))
        if player_id in ids:
            problems.append(f"squad: id {player_id} is used twice")
        ids.add(player_id)
        number = raw.get("number")
        if whole_in(number, 1, 99):
            if int(number) in numbers:
                problems.append(f"squad: shirt number {number} is used twice")
            numbers.add(int(number))
        if raw.get("role") == "GK":
            keepers += 1
    if keepers < 2:
        problems.append(f"squad: need at least 2 goalkeepers (found {keepers})")
    return problems


def mirror_sub_only_problems(before: dict, after: dict) -> list[str]:
    problems: list[str] = []
    for field in ("id", "name", "full_name", "role", "nationality", "date_of_birth", "pos"):
        if str(before.get(field, "")) != str(after.get(field, "")):
            problems.append(f"sub-stats-only mode changed {field}")
    for field in ("number", "age", "height"):
        if int(before.get(field, -1)) != int(after.get(field, -2)):
            problems.append(f"sub-stats-only mode changed {field}")
    before_extras = before.get("extras") if isinstance(before.get("extras"), dict) else {}
    after_extras = after.get("extras") if isinstance(after.get("extras"), dict) else {}
    for key, value in before_extras.items():
        if str(key) == "potential":
            continue
        if key not in after_extras or after_extras[key] != value:
            problems.append(f"sub-stats-only mode changed extra {key}")
    for key in after_extras:
        if str(key) != "potential" and key not in before_extras:
            problems.append(f"sub-stats-only mode added extra {key}")
    return problems


def mirror_lock_problems(before: dict, after: dict, locks: dict, kind: str) -> list[str]:
    problems: list[str] = []
    if kind == "sub_stats":
        sub_keys = [str(key) for key in mirror_ratings().get("sub_stats", [])]
        if all(mirror_lock(locks, key) for key in sub_keys) and before != after:
            problems.append("all sub-stats locked but the player changed")
    else:
        sub_keys = [str(key) for key in mirror_ratings().get("sub_stats", [])]
        if all(mirror_lock(locks, key) for key in CORE_FIELDS + tuple(sub_keys)) \
                and before != after:
            problems.append("every field locked but the player changed")
    for field in ("name", "role", "nationality"):
        if mirror_lock(locks, field) and str(before.get(field, "")) != str(after.get(field, "")):
            problems.append(f"locked {field} changed")
    if mirror_lock(locks, "name") \
            and mirror_resolved_full(before) != str(after.get("full_name", "")):
        problems.append("locked name changed the full name")
    for field in ("number", "age", "height"):
        if mirror_lock(locks, field) and int(before.get(field, -1)) != int(after.get(field, -2)):
            problems.append(f"locked {field} changed")
    if mirror_lock(locks, "age") and str(before.get("date_of_birth", "")) \
            != str(after.get("date_of_birth", "")):
        problems.append("locked age changed the date of birth")
    if mirror_lock(locks, "role") and str(before.get("pos", "")) != str(after.get("pos", "")):
        problems.append("locked role changed the position")
    before_subs = before.get("subs") if isinstance(before.get("subs"), dict) else {}
    after_subs = after.get("subs") if isinstance(after.get("subs"), dict) else {}
    for key in mirror_ratings().get("sub_stats", []):
        name = str(key)
        if mirror_lock(locks, name) \
                and int(before_subs.get(name, -1)) != int(after_subs.get(name, -2)):
            problems.append(f"locked sub-stat {name} changed")
    return problems


def mirror_card_problems(kind: str, before: dict, after: dict) -> list[str]:
    problems: list[str] = []
    subs = after.get("subs") if isinstance(after.get("subs"), dict) else {}
    extras = after.get("extras") if isinstance(after.get("extras"), dict) else {}
    rep = int(extras.get("international_reputation", 1))
    card = mirror_card(subs, str(after.get("role", "")), rep)
    if int(after.get("ovr", -1)) != int(card["ovr"]):
        problems.append("derived overall does not match the card")
    for face, column in FACE_COLUMNS.items():
        if int(after.get(column, -1)) != int(card["face"].get(face, 0)):
            problems.append(f"derived {column} does not match the card")
    for key, column in KEEPER_COLUMNS.items():
        if int(after.get(column, -1)) != int(card["gk"].get(key, 0)):
            problems.append(f"derived {column} does not match the card")
    before_extras = before.get("extras") if isinstance(before.get("extras"), dict) else {}
    if kind == "sub_stats":
        if "potential" in extras and "potential" not in before_extras:
            problems.append("sub-stats-only mode added a potential")
        elif "potential" in before_extras:
            floor = max(int(card["ovr"]), min(94, int(before_extras["potential"])))
            if int(extras.get("potential", -1)) != floor:
                problems.append("potential is not clamped to the final overall and 94")
    else:
        expected = max(int(card["ovr"]), min(94, int(card["ovr"]) + max(
            0, (24 - int(after.get("age", 18))) * 2)))
        if int(extras.get("potential", -1)) != expected:
            problems.append("potential does not follow the overall and age formula")
    return problems


def mirror_coupling_problems(kind: str, club: dict, before: dict, after: dict,
                             locks: dict, index: int) -> list[str]:
    problems: list[str] = []
    players = club.get("players") if isinstance(club.get("players"), list) else []
    others = [row for i, row in enumerate(players) if i != index and isinstance(row, dict)]
    role = str(after.get("role", ""))
    role_unlocked = kind == "randomize" and not mirror_lock(locks, "role")
    name_unlocked = kind == "generate" or (
        kind == "randomize" and not mirror_lock(locks, "name"))
    height_unlocked = kind == "generate" or (
        kind == "randomize" and not mirror_lock(locks, "height"))
    shirt_unlocked = kind == "randomize" and not mirror_lock(locks, "number")
    if kind == "generate":
        keepers = sum(1 for row in others if str(row.get("role", "")) == "GK")
        if keepers < 2 and role != "GK":
            problems.append("generated role is not GK while the squad needs goalkeepers")
    elif role_unlocked:
        keepers = sum(1 for row in players
                      if isinstance(row, dict) and str(row.get("role", "")) == "GK")
        if keepers == 2 and str(before.get("role", "")) == "GK" and role != "GK":
            problems.append("unlocked role dropped the spare goalkeeper")
    if kind == "generate" or role_unlocked:
        if str(after.get("pos", "")) != mirror_position_for(role):
            problems.append("position does not follow the role")
    if kind == "randomize" and not role_unlocked:
        if str(after.get("pos", "")) != str(before.get("pos", "")):
            problems.append("locked role changed the position")
    if height_unlocked:
        low, high = mirror_height_band(role)
        if not low <= int(after.get("height", 0)) <= high:
            problems.append("height is outside the role band")
    if shirt_unlocked and int(after.get("number", 0)) == int(before.get("number", -1)):
        problems.append("unlocked shirt number did not change")
    if name_unlocked:
        taken: dict = {}
        for row in others:
            taken[str(row.get("name", "")).strip().lower()] = True
            taken[mirror_resolved_full(row).strip().lower()] = True
        avoid: dict = {}
        if kind != "generate":
            avoid["name"] = str(before.get("name", ""))
            avoid["full_name"] = mirror_resolved_full(before)
        problems.extend(mirror_name_problems(str(after.get("name", "")),
                                             str(after.get("full_name", "")),
                                             str(after.get("nationality", "")), taken, avoid))
    if kind != "generate" and str(after.get("id", "")) != str(before.get("id", "")):
        problems.append("the player id changed")
    return problems


def mirror_calibration_problems(kind: str, club: dict, before: dict, after: dict,
                                locks: dict) -> list[str]:
    problems: list[str] = []
    subs = after.get("subs") if isinstance(after.get("subs"), dict) else {}
    role = str(after.get("role", ""))
    extras = after.get("extras") if isinstance(after.get("extras"), dict) else {}
    rep = int(extras.get("international_reputation", 1))
    mask = {} if kind == "generate" else (locks or {})
    low, high = mirror_feasible_interval(subs, role, rep, mask)
    ovr = int(after.get("ovr", -1))
    if kind == "sub_stats":
        before_subs = before.get("subs") if isinstance(before.get("subs"), dict) else {}
        before_extras = before.get("extras") if isinstance(before.get("extras"), dict) else {}
        target = mirror_overall(before_subs, str(before.get("role", "")),
                                int(before_extras.get("international_reputation", 1)))
        goal = max(low, min(high, target))
        if ovr != goal:
            problems.append(f"sub-stats-only overall {ovr} missed {goal}")
        return problems
    if kind == "randomize" and mirror_lock(locks, "ovr"):
        target = int(before.get("ovr", 0))
        goal = max(low, min(high, target))
        if ovr != goal:
            problems.append(f"locked Target OVR {target} landed on {ovr} instead of {goal}")
        return problems
    strength = 70
    stature = str(club.get("stature", ""))
    levels = json.loads(STATURES_PATH.read_text(encoding="utf-8")).get("levels", [])
    for level in levels:
        if str(level.get("id", "")) == stature:
            strength = int(level.get("strength", 70))
            break
    want_low = max(40, min(94, strength - 4))
    want_high = max(40, min(94, strength + 4))
    goal_low = max(low, min(high, want_low))
    goal_high = max(low, min(high, want_high))
    if not goal_low <= ovr <= goal_high:
        problems.append(f"overall {ovr} is outside the feasible target range "
                        f"{goal_low} to {goal_high}")
    return problems


def single_player_gen_case_problems(case: object) -> list[str]:
    tag = "C-SETUP-15"
    if not isinstance(case, dict):
        return [f"{tag}: a case is not an object"]
    kind = str(case.get("kind", ""))
    if kind not in ("generate", "randomize", "sub_stats"):
        return [f"{tag}: unknown case kind"]
    club = case.get("club") if isinstance(case.get("club"), dict) else {}
    locks = case.get("locks") if isinstance(case.get("locks"), dict) else {}
    after = case.get("after") if isinstance(case.get("after"), dict) else {}
    if not after:
        return [f"{tag}: the case holds no result player"]
    players = club.get("players") if isinstance(club.get("players"), list) else []
    index = -1
    before: dict = {}
    if kind != "generate":
        index = int(case.get("index", -1))
        if index < 0 or index >= len(players):
            return [f"{tag}: the case index is outside the squad"]
        before = case.get("before") if isinstance(case.get("before"), dict) else {}
        if not before:
            return [f"{tag}: the case holds no starting player"]
    problems: list[str] = []
    if mirror_has_lock_keys(after):
        problems.append("lock state leaked into the player")
    if "club_after" in case and mirror_has_lock_keys(case["club_after"]):
        problems.append("lock state leaked into the club")
    if "again" in case and case["again"] != after:
        problems.append("the same seed did not reproduce the player")
    squad = [dict(row) if isinstance(row, dict) else row for row in players]
    if kind == "generate":
        squad.append(json.loads(json.dumps(after)))
    else:
        squad[index] = json.loads(json.dumps(after))
    detail = mirror_player_detail(after)
    if detail:
        return [f"{tag}: {line}" for line in problems + detail]
    if kind == "sub_stats":
        problems.extend(mirror_sub_only_problems(before, after))
    if kind != "generate":
        problems.extend(mirror_lock_problems(before, after, locks, kind))
    problems.extend(mirror_squad_problems(squad))
    problems.extend(mirror_card_problems(kind, before, after))
    problems.extend(mirror_coupling_problems(kind, club, before, after, locks, index))
    problems.extend(mirror_calibration_problems(kind, club, before, after, locks))
    return [f"{tag}: {line}" for line in problems]


def single_player_gen_problems(cases: object) -> list[str]:
    if not isinstance(cases, list):
        return []
    problems: list[str] = []
    for case in cases:
        problems.extend(single_player_gen_case_problems(case))
    return problems


def club_plant_problems(spec: dict, example: dict) -> list[str]:
    doc = patched(example, spec.get("patch", []))
    return custom_club_problems(doc, str(spec.get("file", example.get("id", ""))))


def prove(path: Path = PLANTS_PATH) -> int:
    problems: list[str] = []
    seed = seeded_league_countries()
    if not seed:
        problems.append("the seed holds no league competition to group")
    problems.extend(region_problems(regions(), seed))
    example = json.loads(EXAMPLE_PATH.read_text(encoding="utf-8"))
    problems.extend(custom_club_problems(example, str(example.get("id", ""))))
    competition = custom_competition_proof.load_example(COMPETITION_PATH)
    table = chains()
    problems.extend(custom_competition_proof.plant_problems({}, competition, table, patched))
    span = seeded_capacity()
    shipped_doc = json.loads(STATURES_PATH.read_text(encoding="utf-8"))
    shipped_levels = shipped_doc.get("levels", [])
    problems.extend(stature_problems(shipped_levels, span, shipped_doc))
    problems.extend(seed_alignment_problems(seed_competitions()))

    document = json.loads(path.read_text(encoding="utf-8"))
    plants = [plant for plant in document.get("plants", []) if isinstance(plant, dict)]
    misses = [plant for plant in plants if plant.get("miss")]
    if not misses:
        problems.append("the corpus holds no must-miss control plant")
    for plant in plants:
        name = str(plant.get("name", ""))
        overrides = plant.get("overrides", {}) or {}
        found: list[str] = []
        if "regions" in overrides:
            found.extend(region_problems(overrides["regions"], seed))
        if "competitions" in overrides or "cups" in overrides or "floors" in overrides \
                or "world" in overrides or "full" in overrides:
            found.extend(payload_problems(overrides))
        if "cup_details" in overrides or "legacy" in overrides:
            found.extend(detail_problems(overrides))
        if "continental_details" in overrides or "toggles" in overrides \
                or "legacy" in overrides or "world" in overrides:
            found.extend(continental_problems(overrides))
        if "statures" in overrides:
            found.extend(stature_problems(overrides["statures"], span))
        if "stature_document" in overrides:
            document = overrides["stature_document"]
            levels = document.get("levels", []) if isinstance(document, dict) else []
            found.extend(stature_problems(levels, span, document))
        if "custom_club" in overrides:
            found.extend(club_plant_problems(overrides["custom_club"], example))
        for case in overrides.get("placement_cases", []):
            found.extend(placement_problems(case))
        if "excision" in overrides:
            found.extend(excision_problems(overrides["excision"]))
        found.extend(load_problems(overrides.get("load_cases", [])))
        found.extend(competition_load_problems(
            overrides.get("competition_load_cases", [])))
        if "custom_install" in overrides:
            found.extend(dynamic_install_problems(overrides["custom_install"]))
        if "save_isolation" in overrides:
            found.extend(save_isolation_problems(overrides["save_isolation"]))
        for case in overrides.get("valuation_cases", []):
            found.extend(valuation_case_problems(case))
        if "single_player_gen" in overrides:
            found.extend(single_player_gen_problems(overrides["single_player_gen"]))
        if "season_start_case" in overrides:
            found.extend(season_start_problems(overrides["season_start_case"]))
        found.extend(alignment_problems(overrides.get("alignment_cases", [])))
        found.extend(note_problems(overrides.get("note_cases", [])))
        found.extend(catchup_problems(overrides.get("catchup_cases", [])))
        for case in overrides.get("detail_cases", []):
            found.extend(detail_case_problems(case))

        if "custom_competition" in overrides:
            found.extend(custom_competition_proof.plant_problems(
                overrides["custom_competition"], competition, table, patched))
        caught = sorted({problem.split(":")[0] for problem in found})
        expected = sorted({str(raw) for raw in plant.get("expected", [])})
        if plant.get("miss"):
            if caught:
                problems.append(f"{name}: a control plant raised {caught}")
            continue
        for raw_id in expected:
            if raw_id not in caught:
                problems.append(f"{name}: {raw_id} was not proved")
        for raw_id in caught:
            if raw_id not in expected:
                problems.append(f"{name}: {raw_id} was raised but not expected")
    for problem in problems:
        print(f"FAIL {problem}", file=sys.stderr)
    if problems:
        return 1
    print(f"proved {len(plants)} plants over {len(chains())} chains and "
          f"{len(regions())} region(s)")
    return 0


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if "--prove" in argv:
        rest = [part for part in argv if part != "--prove"]
        if any(part not in ("--print-summary",) for part in rest):
            return main_for("league-setup", rest)
        return prove()
    return main_for("league-setup", argv)


if __name__ == "__main__":
    sys.exit(main())
