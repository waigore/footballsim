#!/usr/bin/env python3
"""Thin CLI over the shared constraint registry checker, plus a data proof.

``--check``/``--plants``/``--oracle``/``--self-test`` are the shared
``constraints_registry`` pass. ``--prove`` runs the three setup predicates over
the shipped region records and every plant override, so the cascade rule is
proved against the data rather than only declared.
"""

from __future__ import annotations

import argparse
import json
import re
import sqlite3
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from constraints_registry import ROOT, main_for  # noqa: E402

REGIONS_PATH = ROOT / "data" / "league_regions.json"
PLANTS_PATH = ROOT / "data" / "league_setup_plants.json"
TIERS_PATH = ROOT / "scripts" / "data" / "league_tiers.gd"
SEED_PATH = ROOT / "data" / "pl_seed.sqlite"

OFF = ""
TIERS_RE = re.compile(r'"([^"]+)"\s*:\s*\[([^\]]*)\]')


def chains() -> dict[str, list[str]]:
    source = TIERS_PATH.read_text(encoding="utf-8")
    start = source.index("const TIERS")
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


def prove(path: Path = PLANTS_PATH) -> int:
    problems: list[str] = []
    seed = seeded_league_countries()
    if not seed:
        problems.append("the seed holds no league competition to group")
    problems.extend(region_problems(regions(), seed))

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
