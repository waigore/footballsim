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
import re
import sqlite3
import sys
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
CLUB_FORMAT = "footballsim.custom_club"
CLUB_VERSION = 1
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


def payload_problems(floors: dict, competitions: list, cups: list) -> list[str]:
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


def canonical_roles() -> list[str]:
    found = ROLES_RE.search(FORMATIONS_PATH.read_text(encoding="utf-8"))
    return re.findall(r'"([A-Z]+)"', found.group(1)) if found else []


def whole_in(value: object, low: int, high: int) -> bool:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return False
    return float(value).is_integer() and low <= int(value) <= high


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


def stature_problems(levels: list, span: tuple[int, int]) -> list[str]:
    tag = "C-SETUP-07"
    problems: list[str] = []
    last_grade = 0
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
        if not whole_in(level.get("strength"), 45, 92):
            problems.append(f"{tag}: {name} strength is outside 45..92")
    return problems


def placement_problems(case: dict) -> list[str]:
    tag = "C-SETUP-08"
    clubs = {str(club.get("id", "")): club for club in case.get("clubs", [])}
    actives = case.get("actives", [])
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
        club = clubs.get(slot)
        if club is None or int(club.get("stub", 0)) != 0 \
                or club.get("competition_id") not in actives:
            problems.append(f"{tag}: slot {slot} is not a non-stub club in an active league")
    if "before" in case and case.get("before") != case.get("after"):
        problems.append(f"{tag}: placement changed a competition's club count")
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
    tag = "C-SETUP-10"
    problems: list[str] = []
    for case in cases:
        entry = case.get("entry", {})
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
    shipped_levels = json.loads(STATURES_PATH.read_text(encoding="utf-8")).get("levels", [])
    problems.extend(stature_problems(shipped_levels, span))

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
        if "competitions" in overrides or "cups" in overrides or "floors" in overrides:
            found.extend(payload_problems(overrides.get("floors", {}),
                                          overrides.get("competitions", []),
                                          overrides.get("cups", [])))
        if "statures" in overrides:
            found.extend(stature_problems(overrides["statures"], span))
        if "custom_club" in overrides:
            found.extend(club_plant_problems(overrides["custom_club"], example))
        for case in overrides.get("placement_cases", []):
            found.extend(placement_problems(case))
        if "excision" in overrides:
            found.extend(excision_problems(overrides["excision"]))
        found.extend(load_problems(overrides.get("load_cases", [])))
        if "save_isolation" in overrides:
            found.extend(save_isolation_problems(overrides["save_isolation"]))
        for case in overrides.get("valuation_cases", []):
            found.extend(valuation_case_problems(case))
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
