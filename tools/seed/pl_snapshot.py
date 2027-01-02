#!/usr/bin/env python3
"""Build, refresh and ship the multi-competition football seed snapshot.

The snapshot is `data/pl_snapshot.json` (readable source of truth) and the game
loads the SQLite copy `data/pl_seed.sqlite` it produces. Rebuild the database
after every snapshot edit; bump `db_version` so the game replaces its cache.

The seed holds more than one competition: the Premier League, La Liga, the
Bundesliga and the English pyramid share one database, one season window and one
set of stable ids. A club's id is `{FIFA country}-{abbr}{N}` (for example
`ENG-MUN1`) and a player's id is a UUID: both are minted once and kept, so a
promotion, a relegation or a roster refresh never rewrites an identity.
Abbreviations stay display-only.

Usage:
    python tools/seed/pl_snapshot.py seed --competition LL --season 2026
    python tools/seed/pl_snapshot.py fetch --source espn --season 2026 --competition all
    python tools/seed/pl_snapshot.py remap
    python tools/seed/pl_snapshot.py build
    python tools/seed/pl_snapshot.py verify

`seed` creates a competition's clubs and squads from ESPN rosters the first
time a league ships: real clubs, real squads, and the game's own role-based
ratings (ESPN publishes no ratings). `fetch` refreshes only league data (table,
fixtures, player identity and season/career figures) from one source; ratings
are never overwritten by a league refresh.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import sqlite3
import statistics
import ssl
import sys
import time
import unicodedata
import urllib.error
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import sys as _sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import seed_player_names  # noqa: E402
from cup_seed_data import (  # noqa: E402
    CUPS, NORTH_CITIES, PL_EUROPE, PRIORS, SPANISH_NORTH,
    CI_PRELIMINARY, CI_PRELIMINARY_C, CI_SEEDS, ENGLISH_STUBS, GERMAN_STUBS,
    SPANISH_STUBS, DUTCH_STUBS, DUTCH_NORTH_CITIES, FRENCH_STUBS,
    FRENCH_NORTH_CITIES,
)
from uefa_seed_data import (  # noqa: E402
    ACCESS as UEFA_ACCESS,
    ASSOCIATIONS, ASSOCIATION_LEAGUE as UEFA_ASSOCIATION_LEAGUE,
    CLUB_ALIASES as UEFA_ALIASES, COMPETITIONS as UEFA_COMPETITIONS,
    ENTRANTS as UEFA_ENTRANTS, STUBS as UEFA_STUBS, TIER as UEFA_TIER,
)
from conmebol_seed_data import (  # noqa: E402
    ASSOCIATIONS as CONMEBOL_ASSOCIATIONS,
    CLUB_RANKING as CONMEBOL_RANKING,
    COMPETITIONS as CONMEBOL_COMPETITIONS,
    CUPS as CONMEBOL_CUPS,
    ASSOCIATION_LEAGUE as CONMEBOL_ASSOCIATION_LEAGUE,
    BRA_CUP_STUBS, ARG_CUP_STUBS,
    entrants as conmebol_entrants, stubs as conmebol_stubs,
)
from afc_seed_data import (  # noqa: E402
    COMPETITIONS as AFC_COMPETITIONS, FOREIGN as AFC_FOREIGN, HOLDERS as AFC_HOLDERS,
    NATIONALITY as AFC_NATIONALITY,
    SHEET_CLUBS as AFC_SHEET_CLUBS, SLOT_ENTRY as AFC_SLOT_ENTRY,
    afc_problems, afc_slots, afc_stub_rows, zone_of as afc_zone_of,
)
from spain_lower_seed import (  # noqa: E402
    PRIMERA_FEDERACION, SEGUNDA_FEDERACION, RESERVE_OF as SPAIN_LOWER_RESERVE_OF,
)
from portugal_seed import (  # noqa: E402
    LP2 as PORTUGAL_LP2, RESERVE_OF as PORTUGAL_RESERVE_OF,
    PORTUGUESE_STUBS,
)
from belgium_seed import (  # noqa: E402
    JP as BELGIUM_JP, CPL as BELGIUM_CPL, RESERVE_OF as BELGIUM_RESERVE_OF,
    BELGIAN_STUBS,
)
from scotland_seed import (  # noqa: E402
    SL1 as SCOTLAND_SL1, SL2 as SCOTLAND_SL2, SCOTTISH_STUBS,
    verify_problems as scotland_verify_problems,
)
from turkey_seed import (  # noqa: E402
    TSL as TURKEY_TSL, TL1 as TURKEY_TL1, TURKISH_STUBS,
)
from greece_seed import (  # noqa: E402
    GSL as GREECE_GSL, GSL2 as GREECE_GSL2, RESERVE_OF as GREECE_RESERVE_OF,
    GREEK_STUBS,
)
from czech_seed import (  # noqa: E402
    CZ1 as CZECH_CZ1, CZ2 as CZECH_CZ2, RESERVE_OF as CZECH_RESERVE_OF,
    CZECH_STUBS,
)
from norway_seed import (  # noqa: E402
    ELS as NORWAY_ELS, OBO as NORWAY_OBO, ESPN_ALIASES as NORWAY_ESPN_ALIASES,
    NORWEGIAN_STUBS,
)
from austria_seed import (  # noqa: E402
    ABL as AUSTRIA_ABL, AL2 as AUSTRIA_AL2, RESERVE_OF as AUSTRIA_RESERVE_OF,
    ESPN_ALIASES as AUSTRIA_ESPN_ALIASES, AUSTRIAN_STUBS,
)
from poland_seed import (  # noqa: E402
    EKS as POLAND_EKS, PL1 as POLAND_PL1, ESPN_ALIASES as POLAND_ESPN_ALIASES,
    POLISH_STUBS,
)
from south_america_seed import (  # noqa: E402
    TIERS as SA_TIERS, FIRST_TIERS as SA_FIRST_TIERS, ESPN_ALIASES as SA_ESPN_ALIASES,
    URU_CUP_STUBS, ECU_CUP_STUBS,
)
from australia_seed import (  # noqa: E402
    ALM as AUSTRALIA_ALM, ESPN_ALIASES as AUSTRALIA_ESPN_ALIASES, NEW_ZEALAND,
    AUSTRALIAN_STUBS, verify_problems as australia_verify_problems,
)
from japan_seed import (  # noqa: E402
    J1L as JAPAN_J1L, J2L as JAPAN_J2L, ESPN_ALIASES as JAPAN_ESPN_ALIASES,
    ESPN_FIXTURES_FROM, JAPANESE_STUBS, LEVC_BYES,
    verify_problems as japan_verify_problems,
)
from korea_seed import (  # noqa: E402
    KL1 as KOREA_KL1, KL2 as KOREA_KL2, SHEET_CLUBS as KOREA_SHEET_CLUBS,
    FOREIGN as KOREA_FOREIGN, KOREAN_STUBS,
    verify_problems as korea_verify_problems,
)
from denmark_seed import (  # noqa: E402
    DSL as DENMARK_DSL, DSL2 as DENMARK_DSL2, SHEET_CLUBS as DENMARK_SHEET_CLUBS,
    FOREIGN as DENMARK_FOREIGN, DBU_R2, DANISH_STUBS,
    verify_problems as denmark_verify_problems,
)
from sweden_seed import (  # noqa: E402
    ASV as SWEDEN_ASV, SUP as SWEDEN_SUP, SHEET_CLUBS as SWEDEN_SHEET_CLUBS,
    SWEDISH_STUBS, verify_problems as sweden_verify_problems,
)
from switzerland_seed import (  # noqa: E402
    SSL as SWITZERLAND_SSL, SCL as SWITZERLAND_SCL,
    SHEET_CLUBS as SWITZERLAND_SHEET_CLUBS, FOREIGN as SWITZERLAND_FOREIGN,
    SWISS_STUBS, verify_problems as switzerland_verify_problems,
)
from israel_seed import (  # noqa: E402
    IPL as ISRAEL_IPL, IL2 as ISRAEL_IL2, ISRAELI_STUBS,
    verify_problems as israel_verify_problems,
)
from italy_lower_seed import (  # noqa: E402
    SERIE_C, SERIE_D, RESERVE_OF as ITALY_LOWER_RESERVE_OF, SD_RESERVE_STUBS,
    verify_problems as italy_lower_verify_problems,
)

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT / "tools") not in _sys.path:
    _sys.path.insert(0, str(ROOT / "tools"))

import fc_ratings  # noqa: E402  — the shared derive module

SNAPSHOT = ROOT / "data" / "pl_snapshot.json"
SEED_DB = ROOT / "data" / "pl_seed.sqlite"

SCHEMA_VERSION = 3
NATIONALITIES = ROOT / "data" / "nationalities.json"
CACHE_START_FORMATIONS = "data/pl_start_formations.json"
STATELESS = "Stateless"
## ESPN's nationality label against the published table's name, where the two
## disagree but the FIFA code is the same (a birth territory for the parent
## nation). Both sides must resolve to one code or the seed refuses to build.
NATIONALITY_ALIASES = {
    "French Guiana": "Guyana",
    "Comoros Islands": "Comoros",
}
SOURCE_ESPN = "espn"
SOURCE_SOFIFA = "sofifa"
RATINGS_SHEET = ROOT / "data" / "fc_sheet.csv"
ESPN_SITE = "https://site.api.espn.com/apis/site/v2/sports"
ESPN_CORE = "https://sports.core.api.espn.com/v2"

## FIFA alpha-3 codes for the associations the seed ships.
FIFA_COUNTRY = {"England": "ENG", "Wales": "WAL", "Spain": "ESP", "Germany": "GER",
                "Italy": "ITA", "Andorra": "AND", "Netherlands": "NED",
                "France": "FRA", "Brazil": "BRA", "Argentina": "ARG",
                "Portugal": "POR", "Belgium": "BEL", "Scotland": "SCO",
                "Turkey": "TUR", "Greece": "GRE", "Czechia": "CZE",
                "Norway": "NOR", "Austria": "AUT", "Poland": "POL",
                "Colombia": "COL", "Uruguay": "URU", "Ecuador": "ECU",
                "Chile": "CHI",
                "Australia": "AUS", "New Zealand": "NZL", "Japan": "JPN",
                "South Korea": "KOR", "Denmark": "DEN", "Sweden": "SWE",
                "Switzerland": "SUI", "Liechtenstein": "LIE", "Israel": "ISR"}
## Clubs that play in the English pyramid but belong to another association.
## The id carries the club's own country, never its competition's.
COUNTRY_BY_CLUB = {
    ("CH", "CAR"): "Wales",
    ("CH", "SWA"): "Wales",
    ("CH", "WXM"): "Wales",
    ("L2", "NEW"): "Wales",
    ("LL2", "AND"): "Andorra",
    ("ALM", "WEL"): "New Zealand",
    ("ALM", "AKL"): "New Zealand",
    ("SSL", "VAD"): "Liechtenstein",
    ("SCL", "VAD"): "Liechtenstein",
}
## A reserve side ships the senior club's abbreviation: the season refuses it a
## promotion place, and the seed is the only thing that knows a filial by.
RESERVE_OF = {
    "LL2": {"CEL": "CEL", "RSO2": "RSO"},
    "ED": {"JAJ": "AJA", "JAZ": "AZ", "JPS": "PSV", "JUT": "UTR"},
    "LL3": dict(SPAIN_LOWER_RESERVE_OF.get("LL3", {})),
    "LL4": dict(SPAIN_LOWER_RESERVE_OF.get("LL4", {})),
    "LP2": dict(PORTUGAL_RESERVE_OF),
    "CPL": dict(BELGIUM_RESERVE_OF),
    "GSL2": dict(GREECE_RESERVE_OF),
    "CZ2": dict(CZECH_RESERVE_OF),
    "AL2": dict(AUSTRIA_RESERVE_OF),
    "SC3": dict(ITALY_LOWER_RESERVE_OF.get("SC3", {})),
}
CLUB_ID_RE = re.compile(r"^([A-Z]{3})-([A-Z0-9]{2,5})([1-9][0-9]*)$")
PLAYER_ID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
## Every player id is a UUID drawn from this namespace, so a re-seed of the same
## ESPN athlete mints the same id without ever embedding a club.
PLAYER_NAMESPACE = uuid.uuid5(uuid.NAMESPACE_URL, "https://github.com/waigore/footballsim/player")

## The closed v1 formation catalogue. The ids and their line counts must match
## `Formations.FORMATIONS` in scripts/data/formations.gd; `verify` fails otherwise.
FORMATION_CATALOGUE = (
    "4-2-3-1", "4-3-3", "4-4-2", "4-1-4-1", "3-5-2", "5-3-2",
    "3-4-2-1", "3-4-3", "3-4-1-2", "4-2-2-2", "4-3-2-1", "4-3-1-2",
)
DEFAULT_FORMATION = "4-2-3-1"

## External/FIFA/FM labels mapped onto catalogue ids. Values must be catalogue
## ids or `verify` fails; a label not listed here takes the nearest shape by
## line counts and keeps its raw string on the club row for audit.
FORMATION_LABELS = {
    "4-2-3-1": "4-2-3-1", "4-2-3-1 wide": "4-2-3-1", "4-2-3-1 narrow": "4-2-3-1",
    "4-3-3": "4-3-3", "4-3-3 attacking": "4-3-3", "4-3-3 defending": "4-3-3",
    "4-3-3 false 9": "4-3-3",
    "4-4-2": "4-4-2", "4-4-2 classic": "4-4-2", "4-4-2 flat": "4-4-2",
    "4-1-4-1": "4-1-4-1", "4-1-4-1 attacking": "4-1-4-1",
    "3-5-2": "3-5-2", "3-5-2 flat": "3-5-2", "3-5-2 attacking": "3-5-2",
    "5-3-2": "5-3-2", "5-3-2 flat": "5-3-2",
    "3-4-2-1": "3-4-2-1", "3-4-2-1 narrow": "3-4-2-1",
    "3-4-3": "3-4-3", "3-4-3 wide": "3-4-3",
    "3-4-1-2": "3-4-1-2",
    "4-2-2-2": "4-2-2-2", "4-2-2-2 narrow": "4-2-2-2",
    "4-3-2-1": "4-3-2-1", "4-3-1-2": "4-3-1-2",
}


def line_counts(label: str) -> tuple[int, int, int] | None:
    parts = label.split("-")
    if len(parts) < 3:
        return None
    try:
        nums = [int(p) for p in parts]
    except ValueError:
        return None
    if sum(nums) != 10:
        return None
    return nums[0], sum(nums[1:-1]), nums[-1]


def map_formation(raw: str) -> str:
    label = raw.strip().lower()
    if label in FORMATION_LABELS:
        return FORMATION_LABELS[label]
    if label in FORMATION_CATALOGUE:
        return label
    want = line_counts(label)
    if want is None:
        return DEFAULT_FORMATION
    best, best_gap = DEFAULT_FORMATION, 1 << 30
    for cid in FORMATION_CATALOGUE:
        have = line_counts(cid)
        gap = sum(abs(a - b) for a, b in zip(have, want))
        if gap < best_gap:
            best, best_gap = cid, gap
    return best


def _teams_gd_catalogue() -> tuple[str, ...]:
    """Read the catalogue ids straight out of Formations.FORMATIONS in formations.gd."""
    text = (ROOT / "scripts" / "data" / "formations.gd").read_text(encoding="utf-8")
    start = text.index("const FORMATIONS := {")
    end = text.index("\n}\n", start)
    return tuple(re.findall(r'^\t"([0-9]+-[0-9]+(?:-[0-9]+)+)": \[', text[start:end], re.M))


## The four divisions whose managers carry a real preferred system.
TOP_FLIGHTS = ("PL", "LL", "BL", "SA")

## Cited overrides: today's authored identities stay, with a reason each. This
## is the only hand-written map; every other preferred comes from the source.
FORMATION_OVERRIDES = {
    "ENG-AVL1": ("4-4-2", "the authored Villa identity plays a flat 4-4-2"),
    "ENG-NFO1": ("4-4-2", "the authored Forest identity is a stubborn 4-4-2 block"),
    "ENG-CRY1": ("3-5-2", "the authored Palace identity is a back three"),
    "ENG-MCI1": ("4-3-3", "the authored City identity is a 4-3-3"),
}

## The propensity levers a random lower-league profile may vary. Stubbornness and
## reactivity drive the matchday pick, so they are drawn from a centred bell.
LOWER_LEVERS = (
    "reactive", "stubborn", "risk", "patience", "sub_style",
)


def _fnv(text: str) -> int:
    h = 2166136261
    for ch in text.encode("utf-8"):
        h = ((h ^ ch) * 16777619) & 0xFFFFFFFF
    return h


def _unit(seed_text: str, salt: str) -> float:
    """A stable 0..1 draw from one string, so a club never churns."""
    return (_fnv(f"{seed_text}:{salt}") % 100000) / 100000.0


def lower_league_system(club_id: str) -> dict:
    """A manager that never changes: same club id, same system, every rebuild."""
    labels = FORMATION_CATALOGUE
    pool = [labels[_fnv(f"{club_id}:a") % len(labels)]]
    if _unit(club_id, "second") < 0.45:
        alt = labels[_fnv(f"{club_id}:b") % len(labels)]
        if alt != pool[0]:
            pool.append(alt)
    profile = {lever: round(0.2 + 0.6 * _unit(club_id, lever), 2) for lever in LOWER_LEVERS}
    return {
        "preferred_formation": pool[0],
        "second_formation": pool[1] if len(pool) > 1 else "",
        "formation_source": "random",
        "formation_profile": profile,
    }


def start_formation_label(fixture: dict, club_id: str, home: bool) -> str:
    """The raw label ESPN used for this club in one completed fixture, or ''."""
    labels = fixture.get("start_formation") or {}
    return str(labels.get("home" if home else "away", "") or "")


def infer_system(fixtures: list[dict], club_id: str) -> dict:
    """Preferred = the mode of the shapes this club actually started in.

    Only fixtures that kicked off before the snapshot date count. Ties break on
    the most recent match, which is why the fixtures are walked oldest-first and
    a later draw replaces an equal one.
    """
    counts: dict[str, int] = {}
    order: list[str] = []
    for fx in sorted(fixtures, key=lambda f: str(f.get("kickoff", ""))):
        if str(fx.get("home")) == club_id:
            home = True
        elif str(fx.get("away")) == club_id:
            home = False
        else:
            continue
        raw = start_formation_label(fx, club_id, home)
        if raw == "":
            continue
        mapped = map_formation(raw)
        counts[mapped] = counts.get(mapped, 0) + 1
        if mapped in order:
            order.remove(mapped)
        order.append(mapped)
    if not counts:
        return {"preferred_formation": "", "second_formation": "", "formation_source": "none"}
    preferred = order[-1]
    ranked = sorted(order, key=lambda cid: counts[cid])
    total = sum(counts.values())
    second = ""
    for cid in reversed(ranked):
        if cid != preferred and counts[cid] >= 5 and counts[cid] / total >= 0.20:
            second = cid
            break
    source = "espn" if total >= 5 else "thin"
    return {
        "preferred_formation": preferred,
        "second_formation": second,
        "formation_source": source,
        "formation_samples": counts,
    }


def resolved_system(fixtures: list[dict], club_id: str, league_label: str) -> dict:
    if club_id in FORMATION_OVERRIDES:
        mapped, reason = FORMATION_OVERRIDES[club_id]
        return {
            "preferred_formation": mapped, "second_formation": "",
            "formation_source": "override", "formation_note": reason,
        }
    out = infer_system(fixtures, club_id)
    if out.get("formation_source") in ("espn", "thin"):
        return out
    return {
        "preferred_formation": map_formation(league_label) if league_label else DEFAULT_FORMATION,
        "second_formation": "", "formation_source": "league",
    }


def seed_systems(snapshot: dict, targets: list[str]) -> int:
    """Fill every club's preferred and second shape; top flights read the source."""
    fixtures = snapshot.get("fixtures", [])
    by_comp: dict[str, list[dict]] = {}
    for fx in fixtures:
        if not int(fx.get("played", 0)):
            continue
        by_comp.setdefault(str(fx.get("competition_id", "")), []).append(fx)
    for list_name in ["league_fixtures", "cup_fixtures"]:
        for fx in snapshot.get(list_name, []) or []:
            by_comp.setdefault(str(fx.get("competition_id", "")), []).append(fx)
    clubs = snapshot.get("clubs", [])
    league_label = {c["id"]: str(c.get("name", "")) for c in snapshot.get("competitions", [])}
    touched = 0
    for club in clubs:
        club_id = str(club["id"])
        comp = str(club.get("competition_id", ""))
        superseded = str(club.get("superseded_by", ""))
        if superseded:
            continue
        if comp in targets and comp in TOP_FLIGHTS and int(club.get("stub", 0)) == 0:
            system = resolved_system(by_comp.get(comp, []), club_id, "")
            if system["preferred_formation"]:
                if "formation_samples" in system:
                    club["formation_samples"] = system["formation_samples"]
                if "formation_note" in system:
                    club["formation_note"] = system["formation_note"]
                club["preferred_formation"] = system["preferred_formation"]
                club["second_formation"] = system["second_formation"]
                club["formation_source"] = system["formation_source"]
                touched += 1
        elif not str(club.get("preferred_formation", "")):
            system = lower_league_system(club_id)
            club["preferred_formation"] = system["preferred_formation"]
            club["second_formation"] = system["second_formation"]
            club["formation_source"] = system["formation_source"]
            club["formation_profile"] = system["formation_profile"]
            touched += 1
    for comp in snapshot.get("competitions", []):
        label = str(comp.get("short_name", ""))
        cid = str(comp.get("id", ""))
        for club in clubs:
            if str(club.get("competition_id", "")) != cid or str(club.get("preferred_formation", "")):
                continue
            mapped = map_formation(label)
            club["preferred_formation"] = mapped
            club["second_formation"] = ""
            club["formation_source"] = "league"
            touched += 1
    return touched


## One row per shipped competition.
COMPETITIONS = {
    "PL": {
        "espn": "eng.1",
        "name": "Premier League",
        "short_name": "PREMIER LEAGUE",
        "country": "England",
        "strength": (84.0, 71.0),
        "rules": {
            "win_points": 3, "draw_points": 1, "relegation_places": 3,
            "ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 38,
            "season_start": "2026-08-15", "season_end": "2027-05-23",
            "weekend_bias": 0.85, "midweek_matchdays": 5,
        },
    },
    "LL": {
        "espn": "esp.1",
        "name": "La Liga",
        "short_name": "LA LIGA",
        "country": "Spain",
        "strength": (84.0, 71.0),
        "rules": {
            # Spain runs the same 20-club, 38-matchday shape as England. The
            # band counts are La Liga's own: 1-4 UCL, 5th UEL and 6th UECL (the
            # Copa del Rey winner takes a UEL place into the same band), three
            # relegated. Fewer midweek rounds than England: Spain plays more
            # weekend-only rounds, so four rounds move midweek.
            "win_points": 3, "draw_points": 1, "relegation_places": 3,
            "ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 38,
            "season_start": "2026-08-15", "season_end": "2027-05-23",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    "LL2": {
        "espn": "esp.2",
        "name": "La Liga 2",
        "short_name": "LA LIGA 2",
        "country": "Spain",
        "strength": (74.0, 64.0),
        "capacity": (24000, 4000),
        "rules": {
            # Segunda's 22-club, 42-matchday shape and its own end of season:
            # two automatic promotions, a four-team bracket for a third, four
            # RELEGATED labels with nowhere to go (Primera Federación is out of
            # scope) and no European places. The bracket is
            # `segunda_four_two_leg` (wiki DR-20261128-33); reserve sides are
            # barred from the promotion places by the seed's `reserve_of`.
            "win_points": 3, "draw_points": 1, "clubs": 22, "matchdays": 42,
            "promotion_places": 2, "promotion_playoff_places": 4,
            "relegation_places": 4, "playoff_format": "segunda_four_two_leg",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-14", "season_end": "2027-06-06",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    "LL3": {
        "espn": "",
        "source": "wikipedia",
        "name": "Primera Federación",
        "short_name": "PRIMERA FEDERACIÓN",
        "country": "Spain",
        "strength": (68.0, 58.0),
        "capacity": (15000, 1500),
        "rules": {
            # Primera Federación (DR-20261206-02): two 20-club groups over 38
            # matchdays. Each group champion goes up, the 2nd-5th of each group
            # enter a cross-group two-leg ladder for two more places, and the
            # bottom five per group drop to Segunda Federación. No European
            # places. `groups` is the group count; filiales are barred by the
            # seed's `reserve_of`.
            "win_points": 3, "draw_points": 1, "clubs": 20, "groups": 2,
            "promotion_places": 1, "promotion_playoff_places": 4,
            "relegation_places": 5, "playoff_format": "primera_fed_eight",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0, "matchdays": 38,
            "season_start": "2026-08-21", "season_end": "2027-05-30",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    "LL4": {
        "espn": "",
        "source": "wikipedia",
        "name": "Segunda Federación",
        "short_name": "SEGUNDA FEDERACIÓN",
        "country": "Spain",
        "strength": (62.0, 52.0),
        "capacity": (12000, 1000),
        "rules": {
            # Segunda Federación (DR-20261206-02): five 18-club groups over 34
            # matchdays. Each group champion goes up, the 2nd-5th of each group
            # enter a cross-group ladder for five more places, the bottom five
            # per group drop, and the four worst 13ths play a `permanence_places`
            # play-out for two more. Tercera Federación is out of scope, so the
            # floor reads RELEGATED.
            "win_points": 3, "draw_points": 1, "clubs": 18, "groups": 5,
            "promotion_places": 1, "promotion_playoff_places": 4,
            "relegation_places": 5, "permanence_places": 2,
            "playoff_format": "segunda_fed_twenty",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0, "matchdays": 34,
            "season_start": "2026-08-21", "season_end": "2027-05-30",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    "BL": {
        "espn": "ger.1",
        "name": "Bundesliga",
        "short_name": "BUNDESLIGA",
        "country": "Germany",
        "strength": (84.0, 71.0),
        "rules": {
            # The Bundesliga's 18-club, 34-matchday shape. Without a domestic
            # cup in the save, 1-4 go to the Champions League, 5th to the
            # Europa League and 6th to the Conference League. 17th and 18th are
            # relegated, 16th plays the Relegation against 2.BL's third
            # (container #237; the graph itself is #240).
            "win_points": 3, "draw_points": 1, "clubs": 18,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "ucl_places": 4, "uel_places": 1, "uecl_places": 1, "matchdays": 34,
            "season_start": "2026-08-28", "season_end": "2027-05-22",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    "BL2": {
        "espn": "ger.2",
        "name": "2. Bundesliga",
        "short_name": "2. BUNDESLIGA",
        "country": "Germany",
        "strength": (76.0, 62.0),
        "rules": {
            # 18 clubs, 34 matchdays. 1st and 2nd go up, 3rd plays the
            # Relegation against the Bundesliga's 16th; 17th and 18th are
            # relegated. No European bands: the 2.BL podium reads promotion or
            # RELEGATED only (container #237; the graph itself is #240).
            "win_points": 3, "draw_points": 1, "clubs": 18,
            "promotion_places": 2, "promotion_playoff_places": 1,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0, "matchdays": 34,
            "season_start": "2026-08-07", "season_end": "2027-05-23",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    # The English pyramid below the Premier League (#258/#259). Each tier is a
    # 24-club, 46-matchday double round robin; the promotion picture is the
    # 2026/27 one: a tier's top places go up automatically and its next places
    # play the mini-tournament that decides the last promotion, while the
    # tier above sends its bottom places down. `promotion_playoff_places` is the
    # size of that bracket (the band the table paints), and the bracket itself
    # is named by `playoff_format` in LeagueRules' compiled templates.
    #
    # `strength` is the squad band the seed hands a tier (top of the league to
    # the bottom): the pyramid descends, so a promoted side is the weakest club
    # in the division above rather than an equal. `capacity` is the ground-size
    # band used where ESPN publishes no attendance figure.
    "CH": {
        "espn": "eng.2",
        "name": "Championship",
        "short_name": "CHAMPIONSHIP",
        "country": "England",
        "strength": (78.0, 68.0),
        "capacity": (33000, 12000),
        "rules": {
            # 1-2 up, 3-8 into the six-team play-offs for one place; 22-24 down.
            "win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
            "promotion_places": 2, "promotion_playoff_places": 6,
            "relegation_places": 3,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-07", "season_end": "2027-05-10",
            "weekend_bias": 0.85, "midweek_matchdays": 8,
        },
    },
    "L1": {
        "espn": "eng.3",
        "name": "League One",
        "short_name": "LEAGUE ONE",
        "country": "England",
        "strength": (72.0, 63.0),
        "capacity": (28000, 9000),
        "rules": {
            # 1-2 up, 3-6 into the four-team play-offs; 21-24 down.
            "win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
            "promotion_places": 2, "promotion_playoff_places": 4,
            "relegation_places": 4,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-07", "season_end": "2027-05-10",
            "weekend_bias": 0.85, "midweek_matchdays": 8,
        },
    },
    "L2": {
        "espn": "eng.4",
        "name": "League Two",
        "short_name": "LEAGUE TWO",
        "country": "England",
        "strength": (68.0, 59.0),
        "capacity": (20000, 6000),
        "rules": {
            # 1-3 up, 4-7 into the four-team play-offs; 23-24 down.
            "win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
            "promotion_places": 3, "promotion_playoff_places": 4,
            "relegation_places": 2,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-07", "season_end": "2027-05-10",
            "weekend_bias": 0.85, "midweek_matchdays": 8,
        },
    },
    "NL": {
        "espn": "eng.5",
        "name": "National League",
        "short_name": "NATIONAL LEAGUE",
        "country": "England",
        "strength": (64.0, 55.0),
        "capacity": (12000, 3000),
        "rules": {
            # 1 up, 2-7 into the National League's own one-leg ladder for one
            # place; 21-24 read RELEGATED with nowhere further to go (no
            # National League North/South in the save).
            "win_points": 3, "draw_points": 1, "clubs": 24, "matchdays": 46,
            "promotion_places": 1, "promotion_playoff_places": 6,
            "relegation_places": 4,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-08", "season_end": "2027-05-02",
            "weekend_bias": 0.85, "midweek_matchdays": 8,
        },
    },
    # The Italian pair (#420): Serie A on top of Serie B, 20 clubs and 38
    # matchdays each. Serie A's bands are 4 / 1 / 1 Europe with three direct
    # relegation places. Serie B sends two up automatically and runs its own
    # six-team bracket for a third (3rd-8th, skipped when 3rd is more than 14
    # points clear of 4th), drops 18th-20th and plays 16th against 17th over two
    # legs for one more RELEGATED label. Italian ids carry `SA-` / `SB-`.
    "SA": {
        "espn": "ita.1",
        "name": "Serie A",
        "short_name": "SERIE A",
        "country": "Italy",
        "strength": (84.0, 73.0),
        "capacity": (76000, 11000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "relegation_places": 3,
            "ucl_places": 4, "uel_places": 1, "uecl_places": 1,
            "season_start": "2026-08-22", "season_end": "2027-05-23",
            "weekend_bias": 0.88, "midweek_matchdays": 5,
        },
    },
    "SB": {
        "espn": "ita.2",
        "name": "Serie B",
        "short_name": "SERIE B",
        "country": "Italy",
        "strength": (74.0, 64.0),
        "capacity": (36000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "promotion_places": 2, "promotion_playoff_places": 6,
            "promotion_skip_gap": 14, "playoff_format": "serie_b_six",
            "relegation_places": 3, "playout_places": 2,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-22", "season_end": "2027-05-09",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The Italian lower pair (DR-20261225-19, #2587): Serie C (SC3) is 60 clubs
    # in three regional groups of 20 over 38 matchdays, and Serie D (SD) is 162
    # clubs in nine regional groups of 18 over 34 matchdays with a closed floor
    # of two. ESPN has no usable 2026/27 field, so both ship curated from
    # `tools/seed/italy_lower_seed.py` with synthesised squads. Italian ids
    # carry `ITA-`, and the four Serie A U23 sides sit in SC3.
    "SC3": {
        "espn": "",
        "source": "italy",
        "name": "Serie C",
        "short_name": "SERIE C",
        "country": "Italy",
        "strength": (67.0, 57.0),
        "capacity": (14000, 1500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "groups": 3,
            "matchdays": 38, "promotion_places": 1, "promotion_playoff_places": 4,
            "relegation_places": 1, "relegation_playoff_places": 0,
            "playout_places": 4, "promotion_skip_gap": 0,
            "playoff_format": "serie_c_twelve",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-29", "season_end": "2027-05-09",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    "SD": {
        "espn": "",
        "source": "italy",
        "name": "Serie D",
        "short_name": "SERIE D",
        "country": "Italy",
        "strength": (61.0, 51.0),
        "capacity": (10000, 500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "groups": 9,
            "matchdays": 34, "promotion_places": 1, "promotion_playoff_places": 0,
            "relegation_places": 0, "relegation_playoff_places": 0,
            "floor_places": 2, "playout_places": 0, "promotion_skip_gap": 0,
            "playoff_format": "",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-29", "season_end": "2027-05-02",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The Dutch pair (#1010): the Eredivisie (18 clubs, 34 matchdays) over the
    # Eerste Divisie (20 clubs, 38 matchdays). The Eredivisie ships three UCL
    # places, a UEL place and a four-club European play-off band; 17th and 18th
    # drop and 16th plays the nacompetitie against the Eerste Divisie's six
    # period-by-place entrants. The Eerste Divisie promotes two and sends its
    # period and by-place entrants into the same seven-club bracket; its floor
    # reads RELEGATED with nowhere to go (the amateur chain is deferred), so
    # `relegation_places` is 0 and no field carries a promotion place from a
    # Jong side. `period_rounds` is the four published period breaks as data.
    "ER": {
        "espn": "ned.1",
        "name": "Eredivisie",
        "short_name": "EREDIVISIE",
        "country": "Netherlands",
        "strength": (78.0, 68.0),
        "capacity": (52000, 4400),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "ucl_places": 3, "uel_places": 1, "uecl_places": 0,
            "europe_playoff_places": 4,
            "season_start": "2026-08-08", "season_end": "2027-05-16",
            "weekend_bias": 0.88, "midweek_matchdays": 5,
        },
    },
    "ED": {
        "espn": "ned.2",
        "name": "Eerste Divisie",
        "short_name": "EERSTE DIVISIE",
        "country": "Netherlands",
        "strength": (70.0, 60.0),
        "capacity": (22000, 3800),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "promotion_places": 2, "promotion_playoff_places": 6,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "dutch_nacompetitie",
            "period_rounds": "1-9,10-19,20-28,29-38",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-07", "season_end": "2027-05-23",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The French pair (#1232): Ligue 1 and Ligue 2, 18 clubs and 34 matchdays
    # each, no midweek rounds in the 2026/27 window. Ligue 1 paints 4 UCL, 1 UEL
    # and 1 UECL band, drops 17th-18th and sends 16th to a two-leg barrage
    # against the Ligue 2 play-off winner. Ligue 2 promotes two automatically,
    # runs the 3rd-5th stepladder for the barrage place and its floor reads
    # RELEGATED with nowhere to go (Ligue 3 is out of scope). AS Monaco plays in
    # the French pyramid and keeps `FRA` as its association. French ids carry
    # `FRA-`.
    "FL": {
        "espn": "fra.1",
        "name": "Ligue 1",
        "short_name": "LIGUE 1",
        "country": "France",
        "strength": (82.0, 68.0),
        "capacity": (60000, 8000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "ucl_places": 4, "uel_places": 1, "uecl_places": 1,
            "season_start": "2026-08-15", "season_end": "2027-05-23",
            "weekend_bias": 0.9, "midweek_matchdays": 0,
        },
    },
    "FL2": {
        "espn": "fra.2",
        "name": "Ligue 2",
        "short_name": "LIGUE 2",
        "country": "France",
        "strength": (72.0, 62.0),
        "capacity": (22000, 4000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "promotion_places": 2, "promotion_playoff_places": 3,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "french_ligue2_ladder",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-08", "season_end": "2027-05-17",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The Portuguese pair (#1365): Liga Portugal 1 and 2, 18 clubs and 34
    # matchdays each. LP1 drops 17th-18th and sends 16th to a two-leg play-off
    # against the next eligible Liga Portugal 2 club. LP2 promotes two and its
    # bottom two read RELEGATED with no playable tier below (Liga 3 is out of
    # scope); its reserve sides (Benfica B, Porto B) can never take a promotion
    # or play-off place. LP1 pulls from ESPN `por.1`; ESPN has no `por.2`, so LP2
    # ships from the curated `portugal_seed.LP2` snapshot. Portuguese ids carry
    # `POR-`.
    "LP1": {
        "espn": "por.1",
        "name": "Liga Portugal",
        "short_name": "LIGA PORTUGAL",
        "country": "Portugal",
        "strength": (80.0, 66.0),
        "capacity": (64000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "season_start": "2026-08-15", "season_end": "2027-05-23",
            "weekend_bias": 0.9, "midweek_matchdays": 0,
        },
    },
    "LP2": {
        "espn": "",
        "source": "portugal",
        "name": "Liga Portugal 2",
        "short_name": "LIGA PORTUGAL 2",
        "country": "Portugal",
        "strength": (70.0, 58.0),
        "capacity": (20000, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "promotion_places": 2, "promotion_playoff_places": 1,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "portugal_playoff",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-08", "season_end": "2027-05-17",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The Belgian pair (#1383): the Pro League returns to an 18-club classic
    # season (34 matchdays) and the Challenger Pro League ships a house 16-club
    # field (30 matchdays) with one automatic promotion and a 2nd-5th two-leg
    # bracket for the second. The bottom two Pro League clubs go down and the
    # Challenger floor reads RELEGATED (the national division is out of scope).
    # The four U23 sides ship `reserve_of` and can never take a promotion,
    # play-off or Croky Cup place. Both tiers ship curated: ESPN has no usable
    # `bel.1` / `bel.2` feed for this window. Belgian ids carry `BEL-`.
    "JP": {
        "espn": "",
        "source": "belgium",
        "name": "Belgian Pro League",
        "short_name": "PRO LEAGUE",
        "country": "Belgium",
        "strength": (78.0, 64.0),
        "capacity": (29000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "relegation_places": 2, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "season_start": "2026-08-07", "season_end": "2027-05-23",
            "weekend_bias": 0.88, "midweek_matchdays": 0,
        },
    },
    "CPL": {
        "espn": "",
        "source": "belgium",
        "name": "Challenger Pro League",
        "short_name": "CHALLENGER PRO LEAGUE",
        "country": "Belgium",
        "strength": (70.0, 58.0),
        "capacity": (16000, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "promotion_places": 1, "promotion_playoff_places": 4,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "belgium_playoff",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-14", "season_end": "2027-05-02",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    # The Scottish pair (#1485): the 12-club Premiership plays the real 33+5
    # split (198 triple-round-robin fixtures before the split, then a 5-round
    # top-six / bottom-six mini-league generated from the locked MD 33 table),
    # so the seed stores the 198 pre-split fixtures and the game installs the
    # split rounds live. The 10-club Championship plays a 36-matchday quadruple
    # round robin; 1st goes up and 2nd-4th enter the SPFL play-off ladder
    # against the Premiership's 11th. Scottish ids carry `SCO-`.
    "SPL": {
        "espn": "sco.1",
        "name": "Scottish Premiership",
        "short_name": "SCOTTISH PREMIERSHIP",
        "country": "Scotland",
        "strength": (80.0, 64.0),
        "capacity": (60000, 8000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 38,
            "relegation_places": 1, "relegation_playoff_places": 1,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 0, "uecl_places": 2,
            "split_after": 33, "split_size": 6,
            "season_start": "2026-08-01", "season_end": "2027-05-23",
            "weekend_bias": 0.9, "midweek_matchdays": 0,
        },
    },
    "SCH": {
        "espn": "sco.2",
        "name": "Scottish Championship",
        "short_name": "SCOTTISH CHAMPIONSHIP",
        "country": "Scotland",
        "strength": (72.0, 58.0),
        "capacity": (20000, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 10, "matchdays": 36,
            "promotion_places": 1, "promotion_playoff_places": 3,
            "relegation_places": 1, "relegation_playoff_places": 1,
            "floor_places": 0, "playoff_format": "scottish_playoff",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-01", "season_end": "2027-05-02",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    # The SPFL lower pair (#2424): League One (SL1) and League Two (SL2) are
    # 10 clubs over a 36-matchday quadruple round robin. ESPN has no 2026/27
    # `sco.3` or `sco.4` field, so both tiers ship curated from
    # `tools/seed/scotland_seed.py` with synthesised squads. Each tier promotes
    # one directly and sends 2nd-4th into the 4-club SPFL lower play-off, with
    # SL2 on a closed floor of one. Ids carry `SCO-`.
    "SL1": {
        "espn": "",
        "source": "scotland",
        "name": "Scottish League One",
        "short_name": "SCOTTISH LEAGUE ONE",
        "country": "Scotland",
        "strength": (63.0, 54.0),
        "capacity": (9000, 1000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 10, "matchdays": 36,
            "promotion_places": 1, "promotion_playoff_places": 3,
            "relegation_places": 1, "relegation_playoff_places": 1,
            "floor_places": 0, "playoff_format": "scottish_lower_playoff",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-01", "season_end": "2027-05-02",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    "SL2": {
        "espn": "",
        "source": "scotland",
        "name": "Scottish League Two",
        "short_name": "SCOTTISH LEAGUE TWO",
        "country": "Scotland",
        "strength": (55.0, 46.0),
        "capacity": (9000, 1000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 10, "matchdays": 36,
            "promotion_places": 1, "promotion_playoff_places": 3,
            "relegation_places": 0, "relegation_playoff_places": 0,
            "floor_places": 1, "playoff_format": "scottish_lower_playoff",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-01", "season_end": "2027-05-02",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    # The Turkish pair (#1878): the Super Lig (TSL) is 18 clubs over 34
    # matchdays with three direct relegations; 1. Lig (TL1) is 20 clubs over 38
    # matchdays with two automatic promotions and a 3rd-7th play-off ladder for
    # the third. The bottom four TL1 clubs read RELEGATED with nowhere further
    # to go (TFF 2. Lig is out of scope) and no reserve sides ship. Both tiers
    # ship from the same curated snapshot as Belgium: ESPN's `tur.1` exists but
    # `tur.2` carries no field for this window. The TFF Art. 9 head-to-head
    # tiebreak is the `h2h_tiebreak` flag on both tiers. Turkish ids carry `TUR-`.
    "TSL": {
        "espn": "",
        "source": "turkey",
        "name": "Süper Lig",
        "short_name": "SÜPER LIG",
        "country": "Turkey",
        "strength": (78.0, 64.0),
        "capacity": (52000, 8000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "relegation_places": 3, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "h2h_tiebreak": True,
            "season_start": "2026-08-14", "season_end": "2027-05-23",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    "TL1": {
        "espn": "",
        "source": "turkey",
        "name": "1. Lig",
        "short_name": "1. LIG",
        "country": "Turkey",
        "strength": (70.0, 58.0),
        "capacity": (20000, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "promotion_places": 2, "promotion_playoff_places": 5,
            "relegation_places": 0, "floor_places": 4,
            "playoff_format": "turkey_playoff",
            "h2h_tiebreak": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-08-14", "season_end": "2027-05-16",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The Greek pair (#1886): Super League 1 (GSL) is 14 clubs over a 26-matchday
    # regular season before the MD 26 3-way split (Championship 1–4, Europe 5–8
    # with halved points, Relegation 9–14); Super League 2 (GSL2) is a unified
    # 16-club division over 30 matchdays with two automatic promotions, a closed
    # floor of four and three reserve B-sides. Both tiers ship from the same
    # curated snapshot as Turkey: ESPN's `gre.1` exists but the lower tier has
    # no usable field. The EPO head-to-head tiebreak is the `h2h_tiebreak` flag.
    # Greek ids carry `GRE-`.
    "GSL": {
        "espn": "gre.1",
        "source": "greece",
        "name": "Super League 1",
        "short_name": "SUPER LEAGUE 1",
        "country": "Greece",
        "strength": (76.0, 62.0),
        "capacity": (33000, 1500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 14, "matchdays": 36,
            "relegation_places": 2, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "h2h_tiebreak": True,
            "split_after": 26, "split_bands": [4, 4, 6],
            "season_start": "2026-08-22", "season_end": "2027-03-20",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    "GSL2": {
        "espn": "",
        "source": "greece",
        "name": "Super League 2",
        "short_name": "SUPER LEAGUE 2",
        "country": "Greece",
        "strength": (68.0, 56.0),
        "capacity": (22000, 2000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "promotion_places": 2, "promotion_playoff_places": 0,
            "relegation_places": 0, "floor_places": 4,
            "playoff_format": "",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "h2h_tiebreak": True,
            "season_start": "2026-09-12", "season_end": "2027-05-03",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    # The Czech pair (#1892): Chance Liga (CZ1) is 16 clubs over a 30-matchday
    # regular season before the MD 30 3-band split (Championship 1–6, Middle
    # 7–10 locked, Relegation 11–16); Chance Národní Liga (CZ2) is a unified
    # 16-club division over 30 matchdays with one automatic promotion, two
    # barrages and a closed floor of two, plus Slavia Prague B and Baník
    # Ostrava B. Both tiers ship curated: ESPN's `cze.1` exists but the lower
    # tier has no usable field. The LFA head-to-head tiebreak is the
    # `h2h_tiebreak` flag. Czech ids carry `CZE-`.
    "CZ1": {
        "espn": "",
        "source": "czech",
        "name": "Chance Liga",
        "short_name": "CHANCE LIGA",
        "country": "Czechia",
        "strength": (76.0, 62.0),
        "capacity": (19000, 4000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 35,
            "relegation_places": 1, "relegation_playoff_places": 2,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "h2h_tiebreak": True,
            "split_after": 30, "split_bands": [6, 4, 6],
            "season_start": "2026-07-18", "season_end": "2027-05-24",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    "CZ2": {
        "espn": "",
        "source": "czech",
        "name": "Chance Národní Liga",
        "short_name": "CHANCE NARODNI LIGA",
        "country": "Czechia",
        "strength": (68.0, 56.0),
        "capacity": (15000, 2000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "promotion_places": 1, "promotion_playoff_places": 2,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "czech_barrage",
            "h2h_tiebreak": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-07-25", "season_end": "2027-05-17",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    # The Norwegian pair (#1907, DR-20261219-01): a March-November calendar
    # year, 16 clubs and 30 matchdays each, no split. Eliteserien (ELS) drops
    # 15th-16th and sends 14th into the two-leg final against the OBOS-ligaen
    # step-ladder winner; OBOS-ligaen (OBO) promotes 1st-2nd, sends 3rd-6th into
    # the `norway_step_ladder` and reads a closed floor of two. ELS prefers ESPN
    # `nor.1`; OBO ships curated. The NFF order (overall GD and GF before
    # head-to-head) is the `gd_gf_before_h2h` flag. Norwegian ids carry `NOR-`.
    "ELS": {
        "espn": "nor.1",
        "source": "norway",
        "name": "Eliteserien",
        "short_name": "ELITESERIEN",
        "country": "Norway",
        "strength": (74.0, 61.0),
        "capacity": (21000, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "h2h_tiebreak": True, "gd_gf_before_h2h": True,
            "season_start": "2026-03-14", "season_end": "2026-11-29",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    "OBO": {
        "espn": "",
        "source": "norway",
        "name": "OBOS-ligaen",
        "short_name": "OBOS-LIGAEN",
        "country": "Norway",
        "strength": (66.0, 55.0),
        "capacity": (15000, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "promotion_places": 2, "promotion_playoff_places": 4,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "norway_step_ladder",
            "h2h_tiebreak": True, "gd_gf_before_h2h": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-04-06", "season_end": "2026-11-14",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    # The Swedish pair (#2364): Allsvenskan (ASV) and
    # Superettan (SUP) are 16 clubs over 30 matchdays on the April-November
    # calendar year. ASV drops 15th-16th and sends 14th into the two-stage
    # Sweden play-off; SUP promotes 1st-2nd and reads a closed floor of two.
    # Both rank overall GD and GF before head-to-head. ESPN has no Swedish feed
    # the seed reads, so both ship curated with `tools/seed/sweden_seed.py` and
    # sheet squads. Ids carry `SWE-`.
    "ASV": {
        "espn": "",
        "source": "sweden",
        "name": "Allsvenskan",
        "short_name": "ALLSVENSKAN",
        "country": "Sweden",
        "strength": (73.0, 61.0),
        "capacity": (50000, 6500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "relegation_places": 2, "relegation_playoff_places": 1,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 1, "uel_places": 0, "uecl_places": 2,
            "h2h_tiebreak": True, "gd_gf_before_h2h": True,
            "season_start": "2026-04-04", "season_end": "2026-11-08",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    "SUP": {
        "espn": "",
        "source": "sweden",
        "name": "Superettan",
        "short_name": "SUPERETTAN",
        "country": "Sweden",
        "strength": (65.0, 54.0),
        "capacity": (16500, 4000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "promotion_places": 2, "promotion_playoff_places": 2,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "sweden_playoff",
            "h2h_tiebreak": True, "gd_gf_before_h2h": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-04-03", "season_end": "2026-11-07",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    # The Austrian pair (#1897): the Bundesliga (ABL) is 12 clubs over a
    # 22-matchday regular season before the MD 22 6/6 split (Championship 1–6
    # and Qualification 7–12, each a double round robin over 10 more
    # matchdays, every point carried over); the 2. Liga (AL2) is 16 clubs over
    # 30 matchdays with one automatic promotion, a closed floor of three and
    # four reserve sides. The Bundesliga prefers ESPN `aut.1`; the 2. Liga is
    # curated. The Bundesliga head-to-head tiebreak is the `h2h_tiebreak` flag.
    # Austrian ids carry `AUT-`.
    "ABL": {
        "espn": "aut.1",
        "source": "austria",
        "name": "Austrian Bundesliga",
        "short_name": "BUNDESLIGA AUT",
        "country": "Austria",
        "strength": (76.0, 63.0),
        "capacity": (30000, 4600),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 32,
            "relegation_places": 1, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 1,
            "h2h_tiebreak": True,
            "split_after": 22, "split_bands": [6, 6],
            "season_start": "2026-07-24", "season_end": "2027-05-23",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    "AL2": {
        "espn": "",
        "source": "austria",
        "name": "2. Liga",
        "short_name": "2. LIGA",
        "country": "Austria",
        "strength": (67.0, 56.0),
        "capacity": (12000, 2500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 30,
            "promotion_places": 1, "promotion_playoff_places": 0,
            "relegation_places": 0, "floor_places": 3,
            "playoff_format": "",
            "h2h_tiebreak": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-07-24", "season_end": "2027-05-21",
            "weekend_bias": 0.85, "midweek_matchdays": 2,
        },
    },
    # The Danish pair (DR-20261223-01, #2358): 12-club 3F Superliga (DSL) and
    # Betinia Liga (DSL2) over 22 matchdays before the MD 22 6/6 split, each
    # half playing a 10-matchday double round robin with every point, goal
    # difference, goals scored and away goal carried over in full. The tiebreak
    # chain is points, GD, GF, total away goals, club name. DSL drops two
    # directly and DSL2 promotes two with a closed floor of two. Both ship
    # curated with `tools/seed/denmark_seed.py` and sheet squads. Ids carry
    # `DEN-`.
    "DSL": {
        "espn": "",
        "source": "denmark",
        "name": "3F Superliga",
        "short_name": "3F SUPERLIGA",
        "country": "Denmark",
        "strength": (74.0, 62.0),
        "capacity": (38065, 6000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 32,
            "relegation_places": 2, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 1, "uel_places": 0, "uecl_places": 1,
            "h2h_tiebreak": False,
            "tiebreak_order": ["points", "gd", "gf", "away_gf", "name"],
            "split_after": 22, "split_bands": [6, 6],
            "cycle": "europe",
            "season_start": "2026-07-24", "season_end": "2027-05-30",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    "DSL2": {
        "espn": "",
        "source": "denmark",
        "name": "Betinia Liga",
        "short_name": "BETINIA LIGA",
        "country": "Denmark",
        "strength": (67.0, 55.0),
        "capacity": (18100, 3000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 32,
            "promotion_places": 2, "promotion_playoff_places": 0,
            "relegation_places": 0, "floor_places": 2,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "h2h_tiebreak": False,
            "tiebreak_order": ["points", "gd", "gf", "away_gf", "name"],
            "split_after": 22, "split_bands": [6, 6],
            "cycle": "europe",
            "season_start": "2026-07-24", "season_end": "2027-05-30",
            "weekend_bias": 0.85, "midweek_matchdays": 2,
        },
    },
    # The Swiss pair (DR-20261225-21, #2555): the 12-club Swiss Super League
    # (SSL) is a 33-matchday triple round robin (198 pre-split fixtures) before
    # the MD 33 6/6 full-points split; the 10-club Swiss Challenge League (SCL)
    # is a 36-matchday quadruple round robin (180 fixtures). SSL relegates its
    # 12th and sends 11th into the `swiss_barrage` against SCL 2nd; SCL promotes
    # 1st and reads a closed floor of one. Both rank the SFL chain (points, GD,
    # GF, head-to-head, away games in direct encounters, club name). Both ship
    # curated with `tools/seed/switzerland_seed.py` and sheet squads; FC Vaduz
    # carries association `LIE`. Ids carry `SUI-`.
    "SSL": {
        "espn": "",
        "source": "switzerland",
        "name": "Swiss Super League",
        "short_name": "SWISS SUPER LEAGUE",
        "country": "Switzerland",
        "strength": (74.0, 62.0),
        "capacity": (38512, 6158),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 38,
            "relegation_places": 1, "relegation_playoff_places": 1,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 1, "uel_places": 0, "uecl_places": 2,
            "h2h_tiebreak": False,
            "tiebreak_order": ["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf",
                               "h2h_away_games", "name"],
            "h2h_both_legs": False,
            "split_after": 33, "split_size": 6,
            "cycle": "europe",
            "season_start": "2026-07-24", "season_end": "2027-05-30",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    "SCL": {
        "espn": "",
        "source": "switzerland",
        "name": "Swiss Challenge League",
        "short_name": "SWISS CHALLENGE LEAGUE",
        "country": "Switzerland",
        "strength": (67.0, 55.0),
        "capacity": (12850, 2500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 10, "matchdays": 36,
            "promotion_places": 1, "promotion_playoff_places": 1,
            "relegation_places": 0, "floor_places": 1,
            "playoff_format": "swiss_barrage",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "h2h_tiebreak": False,
            "tiebreak_order": ["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf",
                               "h2h_away_games", "name"],
            "h2h_both_legs": False,
            "cycle": "europe",
            "season_start": "2026-07-24", "season_end": "2027-05-30",
            "weekend_bias": 0.85, "midweek_matchdays": 2,
        },
    },
    # The Israeli pair (DR-20261226-01, #2564): the 14-club Ligat Ha'Al (IPL)
    # is a 26-matchday double round robin before the asymmetric 6/8 full-points
    # split — the top six play ten more matchdays to 36, the bottom eight seven
    # more to 33. The 16-club Liga Leumit (IL2) is a 30-matchday double round
    # robin before an 8/8 single-round-robin split to 37, with two automatic
    # promotions and a closed floor of two. Both ship curated with
    # `tools/seed/israel_seed.py` and synthesised squads (no Israeli clubs sit
    # on the EA FC 26 sheet). Ids carry `ISR-`.
    "IPL": {
        "espn": "",
        "source": "israel",
        "name": "Ligat Ha'Al",
        "short_name": "LIGAT HA'AL",
        "country": "Israel",
        "strength": (72.0, 58.0),
        "capacity": (31733, 2700),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 14, "matchdays": 36,
            "relegation_places": 2, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 1, "uel_places": 0, "uecl_places": 2,
            "h2h_tiebreak": False,
            "tiebreak_order": ["points", "gd", "gf", "name"],
            "split_after": 26, "split_bands": [6, 8], "split_legs": [2, 1],
            "cycle": "europe",
            "season_start": "2026-08-22", "season_end": "2027-05-22",
            "weekend_bias": 0.88, "midweek_matchdays": 4,
        },
    },
    "IL2": {
        "espn": "",
        "source": "israel",
        "name": "Liga Leumit",
        "short_name": "LIGA LEUMIT",
        "country": "Israel",
        "strength": (66.0, 54.0),
        "capacity": (8100, 2700),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 16, "matchdays": 37,
            "promotion_places": 2, "promotion_playoff_places": 0,
            "relegation_places": 0, "floor_places": 2,
            "playoff_format": "",
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "h2h_tiebreak": False,
            "tiebreak_order": ["points", "gd", "gf", "name"],
            "split_after": 30, "split_bands": [8, 8], "split_legs": [1, 1],
            "cycle": "europe",
            "season_start": "2026-08-29", "season_end": "2027-05-15",
            "weekend_bias": 0.85, "midweek_matchdays": 4,
        },
    },
    # The Polish pair (#1902): Ekstraklasa (EKS) is 18 clubs over 34 matchdays
    # with no split and three direct relegations; I liga (PL1) is 18 clubs over
    # 34 matchdays with two automatic promotions, 3rd-6th single-leg promotion
    # play-offs (higher-seed hosting) and a closed floor of three. No reserve
    # B-teams. Both tiers use PZPN H2H tiebreakers (`h2h_tiebreak`). Polish ids
    # carry `POL-`.
    "EKS": {
        "espn": "pol.1",
        "source": "poland",
        "name": "Ekstraklasa",
        "short_name": "EKSTRAKLASA",
        "country": "Poland",
        "strength": (74.0, 62.0),
        "capacity": (43000, 5500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "relegation_places": 3, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 2, "uel_places": 1, "uecl_places": 2,
            "h2h_tiebreak": True,
            "season_start": "2026-07-17", "season_end": "2027-05-22",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    "PL1": {
        "espn": "",
        "source": "poland",
        "name": "I liga",
        "short_name": "I LIGA",
        "country": "Poland",
        "strength": (66.0, 56.0),
        "capacity": (54000, 2100),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 18, "matchdays": 34,
            "promotion_places": 2, "promotion_playoff_places": 4,
            "relegation_places": 0, "floor_places": 3,
            "playoff_format": "poland_pl1",
            "h2h_tiebreak": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-07-17", "season_end": "2027-05-22",
            "weekend_bias": 0.85, "midweek_matchdays": 2,
        },
    },
    # A-League Men (DR-20261222-03, #2257): a closed 12-club league on the
    # independent July-June Australian cycle. 26 matches a club (the double
    # round robin plus four third meetings, 156 in all) from 16 October, then a
    # live top-six Finals Series to the early-June Grand Final: 1st is the
    # Premiers, the Grand Final winner the Champions. No promotion, relegation,
    # floor or play-out (`closed`). Asian places are display-only and skip the
    # two New Zealand clubs. Prefers ESPN `aus.1`; ids carry `AUS-`/`NZL-`.
    "ALM": {
        "espn": "aus.1",
        "source": "australia",
        "name": "A-League Men",
        "short_name": "A-LEAGUE MEN",
        "country": "Australia",
        "strength": (68.0, 60.0),
        "capacity": (52500, 16500),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 26,
            "relegation_places": 0, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "closed": True, "cycle": "australia",
            "h2h_tiebreak": True,
            "tiebreak_order": ["points", "gd", "gf", "wins", "h2h_points", "h2h_gd",
                               "fair_play", "away_gd", "away_goals_rate", "home_gd",
                               "home_goals_rate", "lots"],
            "fair_play": {"yellow": 1, "second_yellow": 3, "red": 4},
            "finals": {
                "qualifiers": 6, "away_goals": False, "extra_time": True,
                "rounds": [
                    {"stage": "FINALS_EF", "legs": 1, "dates": ["2027-05-15"],
                     "pairs": [[3, 6], [4, 5]]},
                    {"stage": "FINALS_SF", "legs": 2, "dates": ["2027-05-22", "2027-05-29"],
                     "pairs": [[1, "EF_LOW"], [2, "EF_HIGH"]]},
                    {"stage": "FINALS_GF", "legs": 1, "dates": ["2027-06-05"],
                     "pairs": [["SF_1", "SF_2"]]},
                ],
                "champions_bonus_share": 0.2,
            },
            "honours": {"premiers": "PREMIERS", "champions": "CHAMPIONS"},
            "afc": {"ACLE": 1, "ACLE PO": 1, "ACL2": "AUC",
                    "ineligible_country": "New Zealand"},
            "season_start": "2026-10-16", "season_end": "2027-05-09",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    # J1 League and J2 League (DR-20261222-07, #2282): an August-June season
    # with a winter break, 20 clubs a tier and 38 matchdays. J1 drops three;
    # J2 promotes two plus a 3rd-6th single-leg play-off winner and its bottom
    # three read RELEGATED onto a closed floor. Standings break ties on head to
    # head, then disciplinary points, then lots. Ids carry `JPN-`.
    "J1L": {
        "espn": "jpn.1",
        "source": "japan",
        "name": "J1 League",
        "short_name": "J1 LEAGUE",
        "country": "Japan",
        "strength": (73.0, 65.0),
        "capacity": (72300, 10600),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "relegation_places": 3, "relegation_playoff_places": 0,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "cycle": "europe",
            "h2h_tiebreak": True,
            "tiebreak_order": ["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf",
                               "fair_play", "lots"],
            "fair_play": {"yellow": 1, "second_yellow": 3, "red": 3},
            "afc": {"ACLE": 3, "ACLE PO": 1, "ACL2": "EMPC"},
            "winter_break": {"from": "2026-12-20", "to": "2027-02-12"},
            "season_start": "2026-08-07", "season_end": "2027-06-06",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    "J2L": {
        "espn": "",
        "source": "japan",
        "name": "J2 League",
        "short_name": "J2 LEAGUE",
        "country": "Japan",
        "strength": (65.0, 58.0),
        "capacity": (50000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "promotion_places": 2, "promotion_playoff_places": 4,
            "relegation_places": 0, "floor_places": 3,
            "playoff_format": "japan_playoff",
            "playoff": {
                "pairs": [[3, 6], [4, 5]], "legs": 1, "host": "higher",
                "level_after_90": "higher", "extra_time": False, "penalties": False,
                "dates": ["2027-05-30", "2027-06-05"],
            },
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "cycle": "europe",
            "h2h_tiebreak": True,
            "tiebreak_order": ["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf",
                               "fair_play", "lots"],
            "fair_play": {"yellow": 1, "second_yellow": 3, "red": 3},
            "winter_break": {"from": "2026-12-14", "to": "2027-02-19"},
            "season_start": "2026-08-08", "season_end": "2027-05-23",
            "weekend_bias": 0.9, "midweek_matchdays": 2,
        },
    },
    # K League 1 and K League 2 (DR-20261222-08, #2287): a calendar-year season
    # on the own `korea` cycle, February to November. K League 1 is 12 clubs
    # whose seed carries the 198 triple round-robin fixtures before the MD 33
    # 6/6 split; K League 2 is 14 clubs over a 273-fixture triple round robin
    # on a closed floor. 12th and 1st swap; 10th and 11th meet the K League 2
    # ladder winner and 2nd over two legs. Both rank goals scored before goal
    # difference. ESPN has no K League feed, so both ship curated with
    # `tools/seed/korea_seed.py` and sheet squads. Ids carry `KOR-`.
    "KL1": {
        "espn": "",
        "source": "korea",
        "name": "K League 1",
        "short_name": "K1 LEAGUE",
        "country": "South Korea",
        "strength": (70.0, 63.0),
        "capacity": (66700, 10000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 12, "matchdays": 38,
            "relegation_places": 1, "relegation_playoff_places": 2,
            "promotion_places": 0, "promotion_playoff_places": 0,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "cycle": "korea",
            "h2h_tiebreak": True, "h2h_both_legs": True,
            "tiebreak_order": ["points", "gf", "gd", "wins", "h2h_points", "h2h_gf", "h2h_gd",
                               "club_name"],
            "split_after": 33, "split_size": 6,
            "afc": {"ACLE": 2, "ACLE PS": 1, "ACL2": "KORC"},
            "season_start": "2026-02-28", "season_end": "2026-11-22",
            "weekend_bias": 0.9, "midweek_matchdays": 4,
        },
    },
    "KL2": {
        "espn": "",
        "source": "korea",
        "name": "K League 2",
        "short_name": "K2 LEAGUE",
        "country": "South Korea",
        "strength": (64.0, 57.0),
        "capacity": (44000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 14, "matchdays": 39,
            "promotion_places": 1, "promotion_playoff_places": 4,
            "relegation_places": 0, "floor_places": 0,
            "playoff_format": "korea_playoff",
            "playoff": {
                "ladder": {"pairs": [[4, 5], [3, "W1"]], "legs": 1, "host": "higher",
                           "level_after_90": "higher", "extra_time": False,
                           "penalties": False, "dates": ["2026-11-25", "2026-11-28"]},
                "cross_tier": {"ties": [[11, 2], [10, "LADDER"]], "legs": 2,
                               "first_leg_host": "lower_tier", "away_goals": False,
                               "extra_time": True, "penalties": True, "foreign_cap": 4,
                               "dates": ["2026-12-02", "2026-12-05"]},
            },
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "cycle": "korea",
            "h2h_tiebreak": True, "h2h_both_legs": True,
            "tiebreak_order": ["points", "gf", "gd", "wins", "h2h_points", "h2h_gf", "h2h_gd",
                               "club_name"],
            "season_start": "2026-02-28", "season_end": "2026-11-22",
            "weekend_bias": 0.9, "midweek_matchdays": 5,
        },
    },
    # The Brazilian pair (DR-20261204-01): a calendar-year league, February to
    # December, 20 clubs and 38 matchdays each. Série A drops four; Série B
    # promotes four and its bottom four read RELEGATED with nowhere further to
    # go (Série C is out of scope). The real CBF order sorts standings by
    # points, then WINS, then goal difference (`wins_before_gd`). Brazilian ids
    # carry `BRA-`.
    "BSA": {
        "espn": "bra.1",
        "name": "Brasileirão Série A",
        "short_name": "SÉRIE A",
        "country": "Brazil",
        "strength": (80.0, 68.0),
        "capacity": (78000, 9000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "relegation_places": 4, "wins_before_gd": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-01-28", "season_end": "2026-12-06",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    "BSB": {
        "espn": "bra.2",
        "name": "Brasileirão Série B",
        "short_name": "SÉRIE B",
        "country": "Brazil",
        "strength": (72.0, 62.0),
        "capacity": (36000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 20, "matchdays": 38,
            "promotion_places": 4, "relegation_places": 4, "wins_before_gd": True,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-01-28", "season_end": "2026-12-06",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    # The Argentine pair (DR-20261204-01): the full 2026 AFA law. Primera
    # División is 30 clubs in two 15-club zones, Apertura and Clausura, each a
    # 16-club single-leg play-off, plus a 32-match Annual Table and a 3-year
    # Promedio. Primera Nacional is 36 clubs in two 18-club zones with a
    # neutral Final and a Reducido. Two up, two down. The multi-table state is
    # built by `ArgentinaSeason` at runtime; the seed carries the clubs, their
    # zones (`zone`) and the Promedio priors. Argentine ids carry `ARG-`.
    "APD": {
        "espn": "arg.1",
        "name": "Primera División",
        "short_name": "PRIMERA DIVISIÓN",
        "country": "Argentina",
        "strength": (80.0, 66.0),
        "capacity": (70000, 9000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 30, "matchdays": 16,
            "relegation_places": 2, "playoff_format": "argentina_apd",
            "zones": 2, "zone_size": 15, "annual_matchdays": 32,
            "promedio_years": 3,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-01-25", "season_end": "2026-12-13",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
    "APN": {
        "espn": "arg.2",
        "name": "Primera Nacional",
        "short_name": "PRIMERA NACIONAL",
        "country": "Argentina",
        "strength": (72.0, 62.0),
        "capacity": (34000, 5000),
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": 36, "matchdays": 34,
            "promotion_places": 2, "relegation_places": 4,
            "playoff_format": "argentina_apn",
            "zones": 2, "zone_size": 18,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": "2026-01-25", "season_end": "2026-11-22",
            "weekend_bias": 0.85, "midweek_matchdays": 6,
        },
    },
}


def _sa_tier(espn: str, name: str, short: str, country: str, strength: tuple,
             capacity: tuple, clubs: int, up: int, down: int, start: str, end: str,
             midweek: int = 2) -> dict:
    """A calendar-year South American league tier: straight double round robin."""
    return {
        "espn": espn, "source": "south_america", "name": name, "short_name": short,
        "country": country, "strength": strength, "capacity": capacity,
        "rules": {
            "win_points": 3, "draw_points": 1, "clubs": clubs,
            "matchdays": (clubs - 1) * 2,
            "promotion_places": up, "relegation_places": down,
            "ucl_places": 0, "uel_places": 0, "uecl_places": 0,
            "season_start": start, "season_end": end,
            "weekend_bias": 0.85, "midweek_matchdays": midweek,
        },
    }


# The Colombian, Uruguayan, Ecuadorian and Chilean pairs (#2254): calendar-year
# leagues played as one straight double round robin each (the real Apertura /
# Clausura and play-off formats are simplified), two up and two down, with the
# second tier's floor closed. Ids carry `COL-`, `URU-`, `ECU-` and `CHI-`.
COMPETITIONS.update({
    "CPA": _sa_tier("col.1", "Categoría Primera A", "PRIMERA A", "Colombia", (76.0, 64.0),
                    (46000, 8000), 20, 0, 2, "2026-01-25", "2026-12-06", 4),
    "CPB": _sa_tier("", "Categoría Primera B", "PRIMERA B", "Colombia", (66.0, 58.0),
                    (28000, 3000), 16, 2, 0, "2026-01-31", "2026-11-22"),
    "URU1": _sa_tier("uru.1", "Primera División (Uruguay)", "PRIMERA DIVISIÓN", "Uruguay",
                     (74.0, 62.0), (60000, 3000), 16, 0, 2, "2026-02-01", "2026-11-29"),
    "URU2": _sa_tier("", "Segunda División (Uruguay)", "SEGUNDA DIVISIÓN", "Uruguay",
                     (64.0, 56.0), (12000, 1500), 14, 2, 0, "2026-03-14", "2026-11-21"),
    "ECU1": _sa_tier("ecu.1", "LigaPro Serie A", "SERIE A", "Ecuador", (75.0, 63.0),
                     (59000, 8000), 16, 0, 2, "2026-02-20", "2026-12-06"),
    "ECU2": _sa_tier("", "LigaPro Serie B", "SERIE B", "Ecuador", (64.0, 56.0),
                     (20000, 3000), 10, 2, 0, "2026-03-28", "2026-11-21"),
    "CHI1": _sa_tier("chi.1", "Primera División (Chile)", "PRIMERA DIVISIÓN", "Chile", (74.0, 62.0),
                     (48000, 5000), 16, 0, 2, "2026-02-14", "2026-12-06"),
    "CHI2": _sa_tier("", "Primera B (Chile)", "PRIMERA B", "Chile", (65.0, 57.0),
                     (18000, 2000), 16, 2, 0, "2026-02-21", "2026-11-29"),
})

## The club count a competition ships, used by seed/fetch/verify instead of a
## single 20-club assumption.
CLUB_COUNTS = {cid: int(spec["rules"].get("clubs", 20)) for cid, spec in COMPETITIONS.items()}


PLAYER_ATTRS = ("ovr", "pac", "sho", "pas", "dri", "def", "phy")
GK_ATTRS = ("div", "han", "kic", "ref", "spd")
## Every ability sub-stat a card is derived from, in the sheet's own names.
SUB_STATS = (
    "acceleration", "sprint_speed", "agility", "balance", "reactions",
    "ball_control", "dribbling", "composure", "crossing", "curve",
    "fk_accuracy", "finishing", "heading_accuracy", "long_shots",
    "long_passing", "short_passing", "shot_power", "volleys", "aggression",
    "interceptions", "positioning", "vision", "penalties", "jumping",
    "stamina", "strength", "marking_awareness", "standing_tackle",
    "sliding_tackle", "gk_diving", "gk_handling", "gk_kicking",
    "gk_positioning", "gk_reflexes",
)
## The card extras the snapshot stores beside the sub-stats.
CARD_EXTRAS = (
    "potential", "weak_foot", "skill_moves", "work_rate", "play_styles",
    "traits", "international_reputation",
)
## The sheet's column for each sub-stat; one sheet, every competition.
SHEET_COLUMNS = {
    "acceleration": "movement_acceleration",
    "sprint_speed": "movement_sprint_speed",
    "agility": "movement_agility",
    "balance": "movement_balance",
    "reactions": "movement_reactions",
    "ball_control": "skill_ball_control",
    "dribbling": "skill_dribbling",
    "composure": "mentality_composure",
    "crossing": "attacking_crossing",
    "curve": "skill_curve",
    "fk_accuracy": "skill_fk_accuracy",
    "finishing": "attacking_finishing",
    "heading_accuracy": "attacking_heading_accuracy",
    "long_shots": "power_long_shots",
    "long_passing": "skill_long_passing",
    "short_passing": "attacking_short_passing",
    "shot_power": "power_shot_power",
    "volleys": "attacking_volleys",
    "aggression": "mentality_aggression",
    "interceptions": "mentality_interceptions",
    "positioning": "mentality_positioning",
    "vision": "mentality_vision",
    "penalties": "mentality_penalties",
    "jumping": "power_jumping",
    "stamina": "power_stamina",
    "strength": "power_strength",
    "marking_awareness": "defending_marking_awareness",
    "standing_tackle": "defending_standing_tackle",
    "sliding_tackle": "defending_sliding_tackle",
    "gk_diving": "goalkeeping_diving",
    "gk_handling": "goalkeeping_handling",
    "gk_kicking": "goalkeeping_kicking",
    "gk_positioning": "goalkeeping_positioning",
    "gk_reflexes": "goalkeeping_reflexes",
}
## A club name in the shipped seed against the name the ratings sheet carries.
CLUB_ALIASES = {
    "Bodø/Glimt": "FK Bodø/Glimt",
    "Viking": "Viking FK",
    "Rosenborg": "Rosenborg BK",
    "Tromsø": "Tromsø IL",
    "Molde": "Molde FK",
    "Brann": "SK Brann",
    "Fredrikstad": "Fredrikstad FK",
    "Sandefjord": "Sandefjord Fotball",
    "Sarpsborg 08": "Sarpsborg 08 FF",
    "KFUM Oslo": "KFUM-Kameratene Oslo",
    "Vålerenga": "Vålerenga Fotball",
    "HamKam": "Hamarkameratene",
    "Strømsgodset": "Strømsgodset IF",
    "Haugesund": "FK Haugesund",
    "Bryne": "Bryne FK",
    "Fulham": "Fulham FC",
    "Barcelona": "FC Barcelona",
    "Real Betis": "Real Betis Balompié",
    "Sevilla": "Sevilla FC",
    "Alavés": "Deportivo Alavés",
    "Espanyol": "RCD Espanyol",
    "Deportivo": "RC Deportivo de La Coruña",
    "Osasuna": "CA Osasuna",
    "Celta Vigo": "RC Celta",
    "Levante": "Levante UD",
    "Valencia": "Valencia CF",
    "Getafe": "Getafe CF",
    "Elche": "Elche CF",
    "Málaga": "Málaga CF",
    "Villarreal": "Villarreal CF",
    "Racing Santander": "Racing Santander",
    "Bayern Munich": "FC Bayern München",
    "Mainz": "1. FSV Mainz 05",
    "FC Cologne": "1. FC Köln",
    "Schalke 04": "FC Schalke 04",
    "Hertha Berlin": "Hertha BSC",
    "St. Pauli": "FC St. Pauli",
    "Millwall": "Millwall FC",
    "Reading": "Reading FC",
    "Blackpool": "Blackpool FC",
    "Bayer Leverkusen": "Bayer 04 Leverkusen",
    "Werder Bremen": "SV Werder Bremen",
    "TSG Hoffenheim": "TSG 1899 Hoffenheim",
    "Hamburg SV": "Hamburger SV",
    "Kaiserslautern": "1. FC Kaiserslautern",
    "Arminia Bielefeld": "DSC Arminia Bielefeld",
    "VfL Bochum": "VfL Bochum 1848",
    "VfL Osnabruck": "VfL Osnabrück",
    "Energie Cottbus": "FC Energie Cottbus",
    "Lille": "Lille OSC",
    "Lyon": "Olympique Lyonnais",
    "Marseille": "Olympique de Marseille",
    "Lens": "RC Lens",
    "Stade Rennais": "Stade Rennais FC",
    "AS Monaco": "AS Monaco",
    "Nice": "OGC Nice",
    "Strasbourg": "RC Strasbourg Alsace",
    "Brest": "Stade Brestois 29",
    "Toulouse": "Toulouse FC",
    "Nantes": "FC Nantes",
    "Metz": "FC Metz",
    "Saint-Étienne": "AS Saint-Étienne",
    "Clermont Foot": "Clermont Foot 63",
    "AJ Auxerre": "AJ Auxerre",
    "Angers": "Angers SCO",
    "Lorient": "FC Lorient",
    "Le Havre AC": "Le Havre AC",
    "Paris FC": "Paris FC",
    "Guingamp": "En Avant Guingamp",
    "Grenoble": "Grenoble Foot 38",
    "Dunkerque": "USL Dunkerque",
    "Annecy": "FC Annecy",
    "Rodez Aveyron": "Rodez Aveyron Football",
    "Pau": "Pau FC",
    "Stade Laval": "Stade Lavallois Mayenne FC",
    "Boulogne": "US Boulogne Cote d'Opale",
    "Red Star FC 93": "Red Star FC",
    "AS Nancy Lorraine": "AS Nancy Lorraine",
    "Troyes": "ESTAC Troyes",
    "Le Mans": "Le Mans FC",
    "Olympiacos": "Olympiacos FC",
    "Panathinaikos": "Panathinaikos FC",
    "Red Bull Salzburg": "FC Red Bull Salzburg",
    "Sturm Graz": "SK Sturm Graz",
    "LASK": "LASK Linz",
    "Rapid Wien": "SK Rapid",
    "Austria Wien": "FK Austria Wien",
    "Legia Warsaw": "Legia Warszawa",
    "Rheindorf Altach": "SC Rheindorf Altach",
    "Grazer AK": "Grazer AK 1902",
    "Melbourne City": "Melbourne City FC",
}
CLUB_ALIASES.update({name: sheet for name, sheet in KOREA_SHEET_CLUBS.items() if name != sheet})
CLUB_ALIASES.update({name: sheet for name, sheet in DENMARK_SHEET_CLUBS.items() if name != sheet})
CLUB_ALIASES.update({name: sheet for name, sheet in SWEDEN_SHEET_CLUBS.items() if name != sheet})
CLUB_ALIASES.update({name: sheet for name, sheet in SWITZERLAND_SHEET_CLUBS.items()
                     if name != sheet})
## The line a role plays on. A keeper never matches an outfield sheet row, and
## a defender never takes a striker's profile, however close the birthday.
ROLE_LINES = {
    "GK": "GK",
    "RB": "DEF", "LB": "DEF", "RCB": "DEF", "LCB": "DEF", "CB": "DEF",
    "RWB": "DEF", "LWB": "DEF",
    "CDM": "MID", "RDM": "MID", "LDM": "MID", "CM": "MID", "RM": "MID",
    "LM": "MID",
    "CAM": "FWD", "RW": "FWD", "LW": "FWD", "ST": "FWD", "CF": "FWD",
}
POSITION_LINES = {
    "GK": "GK",
    "RB": "DEF", "LB": "DEF", "CB": "DEF", "RWB": "DEF", "LWB": "DEF",
    "CDM": "MID", "CM": "MID", "RM": "MID", "LM": "MID", "CAM": "MID",
    "RW": "FWD", "LW": "FWD", "ST": "FWD", "CF": "FWD",
}
## A defender is matched only against defenders, a keeper only against a
## keeper; a midfielder and a forward may swap, because the sheet lists a
## winger at LM and a 10 at CM.
LINE_COMPATIBLE = {
    "GK": {"GK"},
    "DEF": {"DEF"},
    "MID": {"MID", "FWD"},
    "FWD": {"FWD", "MID"},
}


## The cover the ratings gate holds the top leagues to, measured on the XI:
## a club's XI is what the sim fields and what most card surfaces open on. The
## whole-squad cover is reported beside it, never gated: a September card sheet
## trails a season's academy call-ups, and a synthesized kid is the honest answer
## for a player the sheet has never carried.
RATINGS_GATE = {"PL": 0.95, "LL": 0.90, "BL": 0.90}


def line_of(role: str) -> str:
    return ROLE_LINES.get(role, "MID")


def compatible(role: str, positions: list[str]) -> bool:
    """Whether a sheet row's positions can be read as this player's role."""
    if not positions:
        return False
    allowed = LINE_COMPATIBLE.get(line_of(role), {"MID"})
    for position in positions:
        if POSITION_LINES.get(position, "MID") in allowed:
            return True
    return False


## ESPN abbreviates some clubs differently from the shipped seed. One map per
## competition, so Bayern's ESPN MUN never collides with Manchester United.
ESPN_ALIASES = {"MAN": "MUN", "MNC": "MCI"}
ALIASES_BY_COMP = {
    "PL": {"MAN": "MUN", "MNC": "MCI"},
    "BL": {"MUN": "FCB"},
}
## Two clubs in one competition can share an ESPN abbreviation (the National
## League ships Harrogate Town and Hartlepool United as `HAR`). The shipped code
## is keyed by ESPN team id there, so the pair cannot collide inside the tier.
ABBR_BY_ESPN_ID = {
    "NL": {"19262": "HGT", "323": "HPL"},
    "SPL": {"261": "DDE"},
}
GREECE_ESPN_ALIASES = {
    "Panetolikos": "Panaitolikos",
    "Asteras Tripoli": "Asteras Tripolis",
    "Iraklis": "Iraklis 1908",
}
STYLE_KEYS = (
    "possession", "tempo", "press", "line", "width", "directness", "crossing",
    "aggression",
)
## The eleven roles every shipped squad fields, in formation order.
ROLE_ORDER = ("GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST")
## ESPN's coarse roster positions (G/D/M/F) map into the slot they fill.
GROUP_ROLES = {
    "G": ["GK"],
    "D": ["RB", "RCB", "LCB", "LB"],
    "M": ["RDM", "LDM", "RW", "CAM", "LW"],
    "F": ["ST", "RW", "LW"],
}
## La Liga's touchline names for the shipped window, in the seed's
## initial-and-surname style. ESPN publishes squads but no coach, and the
## briefing prints a manager line, so the snapshot carries the game's own set.
MANAGERS = {
    "BAR": "H. Flick", "RMA": "X. Alonso", "ATM": "D. Simeone",
    "BET": "M. Pellegrini", "RSO": "S. Francisco", "SEV": "M. Almeyda",
    "RAC": "J. Alberto", "ATH": "E. Valverde", "ALA": "E. Coudet",
    "VIL": "Marcelino", "ESP": "M. González", "DEP": "I. Idiakez",
    "OSA": "J. Arrasate", "CEL": "C. Giráldez", "LEV": "J. Calleja",
    "RAY": "I. Pérez", "VAL": "C. Corberán", "GET": "J. Bordalás",
    "ELC": "E. Sarabia", "MCF": "S. Pellicer",
}
## Managers for the German pair, in the seed's initial-and-surname style, from
## the 2026-27 Bundesliga and 2. Bundesliga personnel tables. ESPN's roster
## `coach` field is stale for the shipped window, so the snapshot keeps its own.
GERMAN_MANAGERS = {
    "BL": {
        "FCA": "M. Baum", "FCU": "M. Lustrinelli", "SVW": "D. Thioune",
        "DOR": "N. Kovač", "ELV": "V. Wagner", "SGE": "A. Hütter",
        "SCF": "J. Schuster", "HSV": "M. Polzin", "TSG": "C. Ilzer",
        "KOE": "R. Wagner", "RBL": "M. Demichelis", "B04": "C. Martínez",
        "M05": "U. Fischer", "BMG": "A. Blessin", "FCB": "V. Kompany",
        "SCP": "R. Kettemann", "S04": "M. Muslić", "VFB": "S. Hoeneß",
    },
    "BL2": {
        "BSC": "S. Leitl", "DSC": "O. Kirch", "BOC": "U. Rösler",
        "EBS": "L. Kornetka", "COT": "C. Wollitz", "SVD": "F. Kohfeldt",
        "SGD": "T. Stamm", "SGF": "H. Vogel", "H96": "S. Wagner",
        "HDH": "F. Schmidt", "FCK": "T. Lieberknecht", "KSC": "M. Senft",
        "KSV": "M. Kniat", "FCM": "P. Sander", "FCN": "M. Klose",
        "OSN": "T. Schultz", "STP": "M. Rapp", "WOB": "T. Strobl",
    },
}
## Real German grounds, in the same shape as the Spanish venues above.

VENUES = {
    "BAR": ("Spotify Camp Nou", "Barcelona", 99354),
    "RMA": ("Santiago Bernabéu", "Madrid", 83186),
    "ATM": ("Riyadh Air Metropolitano", "Madrid", 70460),
    "BET": ("Benito Villamarín", "Seville", 60721),
    "RSO": ("Reale Arena", "San Sebastián", 39500),
    "SEV": ("Ramón Sánchez-Pizjuán", "Seville", 43883),
    "RAC": ("El Sardinero", "Santander", 22222),
    "ATH": ("San Mamés", "Bilbao", 53289),
    "ALA": ("Mendizorroza", "Vitoria-Gasteiz", 19840),
    "VIL": ("Estadio de la Cerámica", "Villarreal", 23500),
    "ESP": ("RCDE Stadium", "Barcelona", 40000),
    "DEP": ("Riazor", "A Coruña", 32660),
    "OSA": ("El Sadar", "Pamplona", 23576),
    "CEL": ("Balaídos", "Vigo", 29000),
    "LEV": ("Ciutat de València", "Valencia", 26354),
    "RAY": ("Estadio de Vallecas", "Madrid", 14708),
    "VAL": ("Mestalla", "Valencia", 49430),
    "GET": ("Coliseum", "Getafe", 16972),
    "ELC": ("Martínez Valero", "Elche", 31388),
    "MCF": ("La Rosaleda", "Málaga", 30044),
    # Bundesliga
    "FCA": ("WWK Arena", "Augsburg", 30660),
    "FCU": ("Stadion An der Alten Försterei", "Berlin", 22012),
    "SVW": ("Weserstadion", "Bremen", 42100),
    "DOR": ("Signal Iduna Park", "Dortmund", 81365),
    "ELV": ("Waldstadion an der Kaiserlinde", "Spiesen-Elversberg", 10000),
    "SGE": ("Deutsche Bank Park", "Frankfurt", 59500),
    "SCF": ("Europa-Park Stadion", "Freiburg im Breisgau", 34700),
    "HSV": ("Volksparkstadion", "Hamburg", 57000),
    "TSG": ("PreZero Arena", "Sinsheim", 30150),
    "KOE": ("RheinEnergieStadion", "Cologne", 49698),
    "RBL": ("Red Bull Arena", "Leipzig", 47800),
    "B04": ("BayArena", "Leverkusen", 30210),
    "M05": ("MEWA Arena", "Mainz", 33305),
    "BMG": ("Borussia-Park", "Mönchengladbach", 54057),
    "FCB": ("Allianz Arena", "Munich", 75000),
    "SCP": ("Home Deluxe Arena", "Paderborn", 15000),
    "S04": ("Veltins-Arena", "Gelsenkirchen", 62271),
    "VFB": ("MHPArena", "Stuttgart", 60058),
    # 2. Bundesliga
    "BSC": ("Olympiastadion", "Berlin", 74649),
    "DSC": ("Schüco-Arena", "Bielefeld", 27332),
    "BOC": ("Vonovia Ruhrstadion", "Bochum", 26000),
    "EBS": ("Eintracht-Stadion", "Braunschweig", 23325),
    "COT": ("LEAG Energie Stadion", "Cottbus", 22528),
    "SVD": ("Merck-Stadion am Böllenfalltor", "Darmstadt", 17650),
    "SGD": ("Rudolf-Harbig-Stadion", "Dresden", 32249),
    "SGF": ("Sportpark Ronhof Thomas Sommer", "Fürth", 16626),
    "H96": ("Heinz von Heiden Arena", "Hanover", 49000),
    "HDH": ("Voith-Arena", "Heidenheim", 15000),
    "FCK": ("Fritz-Walter-Stadion", "Kaiserslautern", 49327),
    "KSC": ("BBBank Wildpark", "Karlsruhe", 34302),
    "KSV": ("Holstein-Stadion", "Kiel", 15034),
    "FCM": ("Avnet Arena", "Magdeburg", 30098),
    "FCN": ("Max-Morlock-Stadion", "Nuremberg", 49923),
    "OSN": ("Stadion an der Bremer Brücke", "Osnabrück", 15741),
    "STP": ("Millerntor-Stadion", "Hamburg", 29546),
    "WOB": ("Volkswagen Arena", "Wolfsburg", 30000),
}

## Grounds for a competition whose abbreviations are shared with another tier
## (Serie B ships Carrarese as `CAR`, the English pyramid already ships Cardiff
## and Carlisle under the same code). These win over `VENUES` for their own
## competition and never leak into a re-seed of another league.
VENUES_BY_COMP = {
    "SA": {
        "LAZ": ("Stadio Olimpico", "Rome", 70634),
        "ROMA": ("Stadio Olimpico", "Rome", 70634),
        "INT": ("San Siro", "Milan", 75923),
        "MIL": ("San Siro", "Milan", 75923),
        "COMO": ("Stadio Giuseppe Sinigaglia", "Como", 13602),
        "JUV": ("Allianz Stadium", "Turin", 41507),
        "FRO": ("Stadio Benito Stirpe", "Frosinone", 16227),
        "BOL": ("Stadio Renato Dall'Ara", "Bologna", 36462),
        "NAP": ("Stadio Diego Armando Maradona", "Naples", 54726),
        "GEN": ("Stadio Luigi Ferraris", "Genoa", 36599),
        "CAG": ("Unipol Domus", "Cagliari", 16416),
        "ATA": ("Gewiss Stadium", "Bergamo", 24950),
        "TOR": ("Stadio Olimpico Grande Torino", "Turin", 27958),
        "MON": ("U-Power Stadium", "Monza", 17102),
        "LEC": ("Stadio Via del Mare", "Lecce", 31533),
        "FIO": ("Stadio Artemio Franchi", "Florence", 43147),
        "PAR": ("Stadio Ennio Tardini", "Parma", 22359),
        "SAS": ("Mapei Stadium", "Reggio Emilia", 21525),
        "VEN": ("Stadio Pier Luigi Penzo", "Venice", 11150),
        "UDI": ("Bluenergy Stadium", "Udine", 25144),
    },
    "SB": {
        "PAL": ("Stadio Renzo Barbera", "Palermo", 36365),
        "MOD": ("Stadio Alberto Braglia", "Modena", 21151),
        "AVE": ("Stadio Partenio-Lombardi", "Avellino", 26000),
        "MAN": ("Stadio Danilo Martelli", "Mantua", 12500),
        "ASC": ("Stadio Cino e Lillo Del Duca", "Ascoli Piceno", 12461),
        "CES": ("Orogel Stadium Dino Manuzzi", "Cesena", 23940),
        "PIS": ("Arena Garibaldi", "Pisa", 25000),
        "BEN": ("Stadio Ciro Vigorito", "Benevento", 16867),
        "SUD": ("Stadio Druso", "Bolzano", 5500),
        "SAM": ("Stadio Luigi Ferraris", "Genoa", 36599),
        "VER": ("Stadio Marcantonio Bentegodi", "Verona", 39211),
        "PAD": ("Stadio Euganeo", "Padua", 32420),
        "CAR": ("Stadio dei Marmi", "Carrara", 10000),
        "CRE": ("Stadio Giovanni Zini", "Cremona", 20641),
        "ENT": ("Stadio Comunale", "Chiavari", 5500),
        "JVS": ("Stadio Romeo Menti", "Castellammare di Stabia", 7642),
        "CAT": ("Stadio Nicola Ceravolo", "Catanzaro", 14650),
        "ARE": ("Stadio Città di Arezzo", "Arezzo", 13128),
        "VIC": ("Stadio Romeo Menti", "Vicenza", 12000),
        "EMP": ("Stadio Carlo Castellani", "Empoli", 16284),
    },
    "LL2": {
        "ALM": ("Estadio de los Juegos Mediterráneos", "Almería", 15000),
        "CAS": ("Estadio de Castalia", "Castellón", 15500),
        "GIR": ("Estadi Montilivi", "Girona", 14624),
        "GRA": ("Estadio Nuevo Los Cármenes", "Granada", 19336),
        "BUR": ("Estadio Municipal de El Plantío", "Burgos", 12200),
        "MLL": ("Estadi Mallorca Son Moix", "Palma", 23142),
        "EIB": ("Estadio Municipal de Ipurua", "Eibar", 8164),
        "COR": ("Estadio El Arcángel", "Córdoba", 21822),
        "LPA": ("Estadio de Gran Canaria", "Las Palmas", 32400),
        "RSG": ("Estadio El Molinón", "Gijón", 30000),
        "OVI": ("Estadio Carlos Tartiere", "Oviedo", 30500),
        "CDS": ("Estadi de la Nova Creu Alta", "Sabadell", 11981),
        "VLL": ("Estadio José Zorrilla", "Valladolid", 27618),
        "TEN": ("Estadio Heliodoro Rodríguez López", "Santa Cruz de Tenerife", 22824),
        "LEG": ("Estadio Municipal de Butarque", "Leganés", 12450),
        "ELD": ("Estadio Nuevo Pepico Amat", "Elda", 4036),
        "CAD": ("Estadio Nuevo Mirandilla", "Cádiz", 20724),
        "CEL": ("Estadio Municipal de Barreiro", "Vigo", 1170),
        "RSO2": ("Instalaciones de Zubieta", "San Sebastián", 1000),
        "ALB": ("Estadio Carlos Belmonte", "Albacete", 17000),
        "AND": ("Estadi Nacional", "Andorra la Vella", 3306),
        "CEU": ("Estadio Municipal Alfonso Murube", "Ceuta", 6500),
    },
}

SCHEMA = """
CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE competition (
    id TEXT PRIMARY KEY, name TEXT NOT NULL, short_name TEXT NOT NULL,
    season_label TEXT NOT NULL, country TEXT NOT NULL DEFAULT '',
    rules TEXT NOT NULL DEFAULT '{}'
);
CREATE TABLE club (
    id TEXT PRIMARY KEY, competition_id TEXT NOT NULL,
    country TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL,
    short TEXT NOT NULL, abbr TEXT NOT NULL, nickname TEXT NOT NULL,
    manager TEXT NOT NULL, stadium TEXT NOT NULL, city TEXT NOT NULL,
    capacity INTEGER NOT NULL, formation TEXT NOT NULL,
    color TEXT NOT NULL, color_dark TEXT NOT NULL, color_light TEXT NOT NULL,
    shorts TEXT NOT NULL, gk_color TEXT NOT NULL, text_color TEXT NOT NULL,
    style_possession REAL, style_tempo REAL, style_press REAL, style_line REAL,
    style_width REAL, style_directness REAL, style_crossing REAL,
    style_aggression REAL,
    stub INTEGER NOT NULL DEFAULT 0, tier INTEGER NOT NULL DEFAULT 0,
    region TEXT NOT NULL DEFAULT '', reserve_of TEXT NOT NULL DEFAULT '',
    preferred_formation TEXT NOT NULL DEFAULT '', second_formation TEXT NOT NULL DEFAULT '',
    formation_source TEXT NOT NULL DEFAULT '', formation_note TEXT NOT NULL DEFAULT '',
    formation_profile TEXT NOT NULL DEFAULT '{}',
    away_kits TEXT NOT NULL DEFAULT '[]'
);
CREATE TABLE competition_member (
    competition_id TEXT NOT NULL, member_kind TEXT NOT NULL,
    member_id TEXT NOT NULL, role TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (competition_id, member_kind, member_id)
);
CREATE TABLE player (
    id TEXT PRIMARY KEY, club_id TEXT NOT NULL, name TEXT NOT NULL,
    full_name TEXT NOT NULL DEFAULT '',
    number INTEGER NOT NULL, role TEXT NOT NULL, pos TEXT NOT NULL,
    ovr INTEGER NOT NULL, pac INTEGER NOT NULL, sho INTEGER NOT NULL,
    pas INTEGER NOT NULL, dri INTEGER NOT NULL, def INTEGER NOT NULL,
    phy INTEGER NOT NULL, height INTEGER NOT NULL,
    gk_div INTEGER, gk_han INTEGER, gk_kic INTEGER, gk_ref INTEGER, gk_spd INTEGER,
    squad TEXT NOT NULL, ord INTEGER NOT NULL, espn_id TEXT, age INTEGER,
    nationality TEXT, date_of_birth TEXT,
    subs TEXT NOT NULL DEFAULT '{}', extras TEXT NOT NULL DEFAULT '{}',
    ratings_matched INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE table_row (
    club_id TEXT PRIMARY KEY, competition_id TEXT NOT NULL,
    position INTEGER NOT NULL, played INTEGER NOT NULL,
    won INTEGER NOT NULL, drawn INTEGER NOT NULL, lost INTEGER NOT NULL,
    gf INTEGER NOT NULL, ga INTEGER NOT NULL, points INTEGER NOT NULL
);
CREATE TABLE fixture (
    id TEXT PRIMARY KEY, competition_id TEXT NOT NULL, matchday INTEGER NOT NULL,
    kickoff TEXT NOT NULL, home_club_id TEXT NOT NULL, away_club_id TEXT NOT NULL,
    home_goals INTEGER NOT NULL, away_goals INTEGER NOT NULL, played INTEGER NOT NULL
);
CREATE TABLE season_stat (
    player_id TEXT PRIMARY KEY, season_label TEXT NOT NULL,
    matches INTEGER NOT NULL, starts INTEGER NOT NULL, minutes INTEGER NOT NULL,
    goals INTEGER NOT NULL, assists INTEGER NOT NULL,
    yellow INTEGER NOT NULL, red INTEGER NOT NULL
);
CREATE TABLE career_stat (
    player_id TEXT PRIMARY KEY, matches INTEGER NOT NULL, goals INTEGER NOT NULL,
    assists INTEGER NOT NULL
);
CREATE TABLE sim_player_stat (
    player_id TEXT PRIMARY KEY, apps INTEGER NOT NULL DEFAULT 0,
    minutes INTEGER NOT NULL DEFAULT 0, goals INTEGER NOT NULL DEFAULT 0,
    assists INTEGER NOT NULL DEFAULT 0, shots INTEGER NOT NULL DEFAULT 0,
    passes INTEGER NOT NULL DEFAULT 0, passes_ok INTEGER NOT NULL DEFAULT 0,
    tackles INTEGER NOT NULL DEFAULT 0, saves INTEGER NOT NULL DEFAULT 0,
    yellow INTEGER NOT NULL DEFAULT 0, red INTEGER NOT NULL DEFAULT 0,
    rating_sum REAL NOT NULL DEFAULT 0, updated_at TEXT NOT NULL DEFAULT ''
);
CREATE TABLE sim_club_stat (
    club_id TEXT PRIMARY KEY, played INTEGER NOT NULL DEFAULT 0,
    won INTEGER NOT NULL DEFAULT 0, drawn INTEGER NOT NULL DEFAULT 0,
    lost INTEGER NOT NULL DEFAULT 0, gf INTEGER NOT NULL DEFAULT 0,
    ga INTEGER NOT NULL DEFAULT 0, points INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL DEFAULT ''
);
CREATE INDEX player_club_idx ON player (club_id);
CREATE INDEX fixture_home_idx ON fixture (home_club_id);
CREATE INDEX fixture_away_idx ON fixture (away_club_id);
CREATE INDEX fixture_comp_idx ON fixture (competition_id);
CREATE INDEX table_comp_idx ON table_row (competition_id);
CREATE INDEX member_comp_idx ON competition_member (competition_id);
CREATE TABLE uefa_access_rank (
    rank INTEGER NOT NULL, competition_id TEXT NOT NULL, round_id TEXT NOT NULL,
    slot_index INTEGER NOT NULL, slot_kind TEXT NOT NULL, slot_detail TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (rank, competition_id, round_id, slot_index)
);
CREATE TABLE uefa_club_prior (
    club_id TEXT NOT NULL, season_index INTEGER NOT NULL, coefficient REAL NOT NULL,
    PRIMARY KEY (club_id, season_index)
);
CREATE TABLE uefa_association_prior (
    association TEXT NOT NULL, season_index INTEGER NOT NULL, coefficient REAL NOT NULL,
    clubs INTEGER NOT NULL, points REAL NOT NULL,
    PRIMARY KEY (association, season_index)
);
CREATE TABLE uefa_rank_prior (
    association TEXT PRIMARY KEY, rank INTEGER NOT NULL
);
CREATE TABLE conmebol_club_ranking (
    club_id TEXT PRIMARY KEY, association TEXT NOT NULL, score REAL NOT NULL
);
CREATE TABLE club_zone (
    club_id TEXT PRIMARY KEY, competition_id TEXT NOT NULL, zone TEXT NOT NULL DEFAULT ''
);
CREATE TABLE promedio_prior (
    club_id TEXT PRIMARY KEY, points INTEGER NOT NULL DEFAULT 0,
    played INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE afc_club_order (
    club_id TEXT PRIMARY KEY, association TEXT NOT NULL, zone TEXT NOT NULL,
    slot INTEGER NOT NULL
);
"""

# ------------------------------------------------------------------ helpers --


def slug(text: str) -> str:
    norm = unicodedata.normalize("NFKD", text)
    ascii_text = norm.encode("ascii", "ignore").decode("ascii")
    out = "".join(c if c.isalnum() else "-" for c in ascii_text.lower())
    return "-".join(part for part in out.split("-") if part)


def surname_key(name: str) -> str:
    """Match key: last word of a name, accent- and punctuation-free."""
    words = [w for w in name.replace(".", " ").split() if w]
    return slug(words[-1]) if words else slug(name)


def initial_key(name: str) -> str:
    words = [w for w in name.replace(".", " ").split() if w]
    return words[0][0].lower() if len(words) > 1 else ""


_NAME_PUNCTUATION = "-'\u2019\u00b7."
_STRIP_LEADING = "-'\u2019\u00b7.,"
_STRIP_TRAILING = "-'\u2019\u00b7,"


def sanitize_full_name(raw: str) -> str:
    """A clean Latin full name: drop control/format and non-Latin script runs."""
    text = unicodedata.normalize("NFC", str(raw or ""))
    out: list[str] = []
    prev_latin = False
    for ch in text:
        category = unicodedata.category(ch)
        if category in ("Cc", "Cf", "Cs"):
            continue
        if category.startswith("L"):
            if "LATIN" in unicodedata.name(ch, ""):
                out.append(ch)
                prev_latin = True
            else:
                out.append(" ")
                prev_latin = False
            continue
        if category.startswith("M"):
            if prev_latin:
                out.append(ch)
            continue
        prev_latin = False
        if category.startswith("N") or ch.isdigit():
            out.append(ch)
        elif ch in _NAME_PUNCTUATION:
            out.append(ch)
        else:
            out.append(" ")
    cleaned = " ".join("".join(out).split())
    while cleaned and cleaned[0] in _STRIP_LEADING:
        cleaned = cleaned[1:].lstrip()
    while cleaned and (
        cleaned[-1] in _STRIP_TRAILING
        or (cleaned[-1] == "." and len(cleaned) > 1 and cleaned[-2].isspace())
    ):
        cleaned = cleaned[:-1].rstrip()
    return cleaned


def is_synthesized_club(club: dict) -> bool:
    """A club with no licensed sheet row or ESPN identity is synthesized."""
    if str(club.get("sheet_club") or "").strip():
        return False
    for player in club.get("players", []):
        if str(player.get("espn_id") or "").strip() \
                or str(player.get("date_of_birth") or "").strip():
            return False
    return True


def _preferred_full_name(player: dict) -> str:
    for key in ("espn_full_name", "full_name"):
        value = sanitize_full_name(str(player.get(key) or ""))
        if value:
            return value
    name = str(player.get("name") or "")
    return sanitize_full_name(name) or name


def _matched_full_name(row: dict, player: dict) -> str:
    sheet_name = sanitize_full_name(str(row.get("long_name") or ""))
    if sheet_name:
        return sheet_name
    espn_name = sanitize_full_name(str(player.get("espn_full_name") or ""))
    if espn_name:
        return espn_name
    name = str(player.get("name") or "")
    return sanitize_full_name(name) or name


def _apply_synthesized_names(club: dict) -> None:
    """Regenerate a synthesized squad's names deterministically from its club key."""
    taken_names: set[str] = set()
    taken_full: set[str] = set()
    club_key = str(club.get("name") or club.get("id") or "")
    for slot, player in enumerate(club.get("players", [])):
        nationality = str(player.get("nationality") or club.get("country") or "")
        pair = seed_player_names.generate_pair(
            nationality, club_key, slot, 0, taken_names, taken_full)
        player["name"] = pair["name"]
        player["full_name"] = pair["full_name"]
        taken_names.add(seed_player_names.normalise(pair["name"]))
        taken_full.add(seed_player_names.normalise(pair["full_name"]))


def load(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    return upgrade(data)


def save(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


def upgrade(data: dict) -> dict:
    """Lift a single-competition snapshot into the multi-competition shape."""
    if isinstance(data.get("competitions"), list):
        for club in data.get("clubs", []):
            club.setdefault("competition_id", "PL")
        for row in data.get("table", []):
            row.setdefault("competition_id", "PL")
        for fx in data.get("fixtures", []):
            fx.setdefault("competition_id", "PL")
        return data
    primary = data.get("competition") or {
        "id": "PL", "name": "Premier League", "short_name": "PREMIER LEAGUE",
    }
    cid = str(primary.get("id", "PL"))
    spec = COMPETITIONS.get(cid, COMPETITIONS["PL"])
    data["competitions"] = [{
        "id": cid, "name": primary.get("name", spec["name"]),
        "short_name": primary.get("short_name", spec["short_name"]),
        "country": spec["country"], "espn": spec["espn"], "rules": spec["rules"],
    }]
    data.pop("competition", None)
    for club in data.get("clubs", []):
        club.setdefault("competition_id", cid)
    for row in data.get("table", []):
        row.setdefault("competition_id", cid)
    for fx in data.get("fixtures", []):
        fx.setdefault("competition_id", cid)
    data["schema_version"] = SCHEMA_VERSION
    return data


def spec_for(competition_id: str) -> dict:
    if competition_id in CUPS:
        return CUPS[competition_id]
    if competition_id in CONMEBOL_CUPS:
        return CONMEBOL_CUPS[competition_id]
    if competition_id in UEFA_COMPETITIONS:
        return UEFA_COMPETITIONS[competition_id]
    if competition_id in CONMEBOL_COMPETITIONS:
        return CONMEBOL_COMPETITIONS[competition_id]
    if competition_id in AFC_COMPETITIONS:
        return AFC_COMPETITIONS[competition_id]
    if competition_id not in COMPETITIONS:
        raise SystemExit(f"unknown competition {competition_id}; known: "
                         + ", ".join(list(COMPETITIONS) + list(CUPS)
                                     + list(UEFA_COMPETITIONS)
                                     + list(CONMEBOL_COMPETITIONS)
                                     + list(CONMEBOL_CUPS)
                                     + list(AFC_COMPETITIONS)))
    return COMPETITIONS[competition_id]


def club_id_for(competition_id: str, abbr: str, taken: set[str],
                country: str = "") -> str:
    """Mint a club's permanent id: `{FIFA country}-{abbr}{N}`.

    `N` starts at 1 for every (country, abbr) pair and only moves on when the
    pair is already in use, so two Barnets in two countries never collide.
    `country` names a UEFA stub's own association; a domestic club reads its
    competition's country instead.
    """
    stem = f"{club_country(competition_id, abbr, country)}-{abbr}"
    n = 1
    while f"{stem}{n}" in taken:
        n += 1
    return f"{stem}{n}"


def club_country(competition_id: str, abbr: str, declared: str = "") -> str:
    if competition_id in UEFA_COMPETITIONS or competition_id in CONMEBOL_COMPETITIONS \
            or competition_id in AFC_COMPETITIONS:
        if len(declared) == 3 and declared.isupper():
            return declared
        return FIFA_COUNTRY.get(declared, "ENG")
    default = str(spec_for(competition_id)["country"])
    name = str(COUNTRY_BY_CLUB.get((competition_id, abbr), default))
    return FIFA_COUNTRY.get(name, "ENG")


def player_id_for(espn_id: str, club_name: str, player_name: str, taken: set[str]) -> str:
    """Mint a player's UUID: keyed on the ESPN athlete, never on the club.

    The seed can list the same athlete under two clubs (a stale roster), so a
    taken key falls back to the club it was first seen at. Assigned once and
    stored in the snapshot; a refresh keeps whatever id the player already has.
    """
    key = f"espn:{espn_id}" if espn_id else f"name:{club_name}|{player_name}"
    player = str(uuid.uuid5(PLAYER_NAMESPACE, key))
    if player in taken:
        player = str(uuid.uuid5(PLAYER_NAMESPACE, f"{key}|{club_name}"))
    n = 2
    while player in taken:
        player = str(uuid.uuid5(PLAYER_NAMESPACE, f"{key}|{club_name}#{n}"))
        n += 1
    return player


def shippable_abbr(competition_id: str, abbr: str, espn_id: str = "") -> str:
    """The abbreviation the seed ships for a competition's ESPN team.

    An ESPN team id wins over the abbreviation, so a tier that ships two clubs
    under one short code can still name both (see ABBR_BY_ESPN_ID).
    """
    by_id = ABBR_BY_ESPN_ID.get(competition_id, {}).get(str(espn_id))
    if by_id:
        return by_id
    up = str(abbr).upper()
    return ALIASES_BY_COMP.get(competition_id, ESPN_ALIASES).get(up, up)


def comp_clubs(snapshot: dict, competition_id: str) -> list[dict]:
    return [c for c in snapshot.get("clubs", []) if str(c.get("competition_id", "PL")) == competition_id]


def get_json(url: str, tries: int = 4, missing_ok: bool = False) -> dict:
    """GET a JSON payload; a 404 is an empty payload when `missing_ok`.

    ESPN has no statistics resource for an athlete who has not featured, so a
    mid-season refresh must read "no line" rather than fail the whole run.
    """
    context = ssl.create_default_context()
    try:  # macOS framework Pythons often ship without a system CA bundle.
        import certifi

        context = ssl.create_default_context(cafile=certifi.where())
    except ImportError:
        pass
    for attempt in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "footballsim-seed/1.0"})
            with urllib.request.urlopen(req, timeout=30, context=context) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if missing_ok and exc.code == 404:
                return {}
            if attempt == tries - 1:
                raise SystemExit(f"fetch failed: {url}: {exc}") from exc
            time.sleep(1.5 * (attempt + 1))
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
            if attempt == tries - 1:
                raise SystemExit(f"fetch failed: {url}: {exc}") from exc
            time.sleep(1.5 * (attempt + 1))
    return {}


# -------------------------------------------------------------------- fetch --


def fetch_table(competition_id: str, season: int, snapshot: dict) -> dict[str, str]:
    """Fill table rows; return ESPN team id -> club id."""
    league = spec_for(competition_id)["espn"]
    data = get_json(f"https://site.api.espn.com/apis/v2/sports/soccer/{league}/standings?season={season}")
    entries = [entry for entry, _zone in _standing_entries(data)]
    clubs = comp_clubs(snapshot, competition_id)
    by_abbr = {c["abbr"].upper(): c["id"] for c in clubs}
    by_name = {slug(c["name"]): c["id"] for c in clubs}
    rows: dict[str, dict] = {}
    espn_ids: dict[str, str] = {}
    for entry in entries:
        abbr = entry["team"]["abbreviation"].upper()
        club_id = by_name.get(slug(entry["team"].get("displayName", "")))
        if club_id is None:
            club_id = by_abbr.get(shippable_abbr(competition_id, abbr, entry["team"].get("id", "")))
        if club_id is None:
            continue
        espn_ids[str(entry["team"]["id"])] = club_id
        stats = {s["name"]: s.get("value") for s in entry["stats"] if s.get("value") is not None}
        rows[club_id] = {
            "club_id": club_id, "competition_id": competition_id,
            "position": int(stats.get("rank", 0)),
            "played": int(stats.get("gamesPlayed", 0)),
            "won": int(stats.get("wins", 0)),
            "drawn": int(stats.get("ties", 0)),
            "lost": int(stats.get("losses", 0)),
            "gf": int(stats.get("pointsFor", 0)),
            "ga": int(stats.get("pointsAgainst", 0)),
            "points": int(stats.get("points", 0)),
        }
    others = [r for r in snapshot.get("table", []) if str(r.get("competition_id", "PL")) != competition_id]
    snapshot["table"] = others + sorted(rows.values(), key=lambda r: r["position"])
    return espn_ids


def fetch_fixtures(competition_id: str, season: int, espn_ids: dict[str, str]) -> list[dict]:
    league = spec_for(competition_id)["espn"]
    prefix = slug(competition_id)
    events: dict[str, dict] = {}
    floor = ESPN_FIXTURES_FROM.get(competition_id, "")
    for year in (season, season + 1):
        data = get_json(f"{ESPN_SITE}/soccer/{league}/scoreboard?dates={year}&limit=1000")
        for event in data.get("events", []):
            if int(event.get("season", {}).get("year", 0)) != season:
                continue
            if floor and str(event.get("date", ""))[:10] < floor:
                continue
            events[event["id"]] = event
    fixtures: list[dict] = []
    for event in sorted(events.values(), key=lambda e: e["date"]):
        comp = event["competitions"][0]
        sides = {c["homeAway"]: c for c in comp["competitors"]}
        home = espn_ids.get(str(sides["home"]["team"]["id"]))
        away = espn_ids.get(str(sides["away"]["team"]["id"]))
        if home is None or away is None:
            continue
        played = bool(comp["status"]["type"].get("completed")) or comp["status"]["type"]["name"] in (
            "STATUS_FULL_TIME",
            "STATUS_FINAL",
        )
        fixtures.append(
            {
                "id": f"{prefix}-espn-{event['id']}",
                "competition_id": competition_id,
                "matchday": int(event.get("week", {}).get("number", 0) or 0),
                "kickoff": str(event["date"])[:10],
                "home": home,
                "away": away,
                "home_goals": int(sides["home"].get("score", 0) or 0) if played else 0,
                "away_goals": int(sides["away"].get("score", 0) or 0) if played else 0,
                "played": 1 if played else 0,
            }
        )
    return fixtures


def fetch_start_formations(competition_id: str, fixtures: list[dict],
                            cache: dict[str, dict]) -> int:
    """Attach the shape each side actually started in to every completed fixture.

    ESPN's match summary carries `rosters[].formation`. One call per completed
    match, cached on disk, and only for events not already captured.
    """
    league = spec_for(competition_id)["espn"]
    events = [fx for fx in fixtures if int(fx.get("played", 0))
              and "espn-" in str(fx.get("id", ""))]
    events = [fx for fx in events if str(fx["id"]) not in cache]

    def pull(fx: dict) -> tuple[str, dict]:
        event_id = str(fx["id"]).rsplit("-", 1)[-1]
        data = get_json(f"{ESPN_SITE}/soccer/{league}/summary?event={event_id}", missing_ok=True)
        labels: dict[str, str] = {}
        for side in data.get("rosters", []) or []:
            key = str(side.get("homeAway", ""))
            formation = str(side.get("formation", "") or "")
            if key in ("home", "away") and formation:
                labels[key] = formation
        return str(fx["id"]), labels

    filled = 0
    if events:
        with ThreadPoolExecutor(max_workers=6) as pool:
            for event_id, labels in pool.map(pull, events):
                cache[event_id] = labels
    for fx in fixtures:
        labels = cache.get(str(fx.get("id", "")))
        if labels:
            fx["start_formation"] = labels
            filled += 1
    return filled


def cmd_systems(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    targets = list(TOP_FLIGHTS) if args.competition == "all" else [args.competition]
    cache_path = ROOT / CACHE_START_FORMATIONS
    cache: dict[str, dict] = {}
    if cache_path.exists():
        cache = json.loads(cache_path.read_text(encoding="utf-8"))
    for cid in targets:
        fixtures = [fx for fx in snapshot.get("fixtures", [])
                    if str(fx.get("competition_id", "")) == cid]
        filled = fetch_start_formations(cid, fixtures, cache)
        print(f"start formations {cid}: {filled} fixtures")
    cache_path.write_text(json.dumps(cache, indent=1, sort_keys=True), encoding="utf-8")
    touched = seed_systems(snapshot, targets)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    print(f"systems: {touched} clubs assigned a preferred shape, db_version {snapshot['db_version']}")
    return 0


def _stat_map(payload: dict) -> dict[str, float]:
    out: dict[str, float] = {}
    for cat in payload.get("splits", {}).get("categories", []):
        for stat in cat.get("stats", []):
            try:
                out[stat["name"]] = float(stat.get("value", 0) or 0)
            except (TypeError, ValueError):
                continue
    return out


def _player_stats(competition_id: str, athlete_id: str, season: int) -> dict:
    league = spec_for(competition_id)["espn"]
    season_stats = _stat_map(
        get_json(
            f"{ESPN_CORE}/sports/soccer/leagues/{league}/seasons/{season}/types/1/athletes/{athlete_id}/statistics/0",
            missing_ok=True,
        )
    )
    career = _stat_map(
        get_json(
            f"{ESPN_CORE}/sports/soccer/leagues/{league}/athletes/{athlete_id}/statistics/0",
            missing_ok=True,
        )
    )
    return {
        "season": {
            "matches": int(season_stats.get("appearances", 0)),
            "starts": int(season_stats.get("starts", 0)),
            "minutes": int(season_stats.get("minutes", 0)),
            "goals": int(season_stats.get("totalGoals", season_stats.get("goals", 0))),
            "assists": int(season_stats.get("goalAssists", 0)),
            "yellow": int(season_stats.get("yellowCards", 0)),
            "red": int(season_stats.get("redCards", 0)),
        },
        "career": {
            "matches": int(career.get("appearances", 0)),
            # ESPN's career payload carries goals but no assists; -1 means
            # "not in the snapshot" so the page prints a dash, never a fake 0.
            "goals": int(career.get("totalGoals", career.get("goals", -1))),
            "assists": int(career.get("goalAssists", -1)),
        },
    }


def fetch_players(competition_id: str, season: int, snapshot: dict, espn_ids: dict[str, str]) -> None:
    """Match shard players to ESPN rosters, then pull identity and figures."""
    league = spec_for(competition_id)["espn"]

    def roster(club_id: str, espn_team: str) -> tuple[str, list]:
        data = get_json(f"{ESPN_SITE}/soccer/{league}/teams/{espn_team}/roster?season={season}")
        return club_id, data.get("athletes", [])

    rosters: dict[str, list] = {}
    with ThreadPoolExecutor(max_workers=6) as pool:
        jobs = [pool.submit(roster, club, team) for team, club in espn_ids.items()]
        for job in jobs:
            club_id, athletes = job.result()
            rosters[club_id] = athletes

    season_stats: list[dict] = []
    career_stats: list[dict] = []
    matched: list[tuple[dict, str]] = []
    for club in comp_clubs(snapshot, competition_id):
        athletes = rosters.get(club["id"], [])
        for player in club["players"]:
            key = (surname_key(player["name"]), initial_key(player["name"]))
            for athlete in athletes:
                if (surname_key(athlete.get("shortName", "")), initial_key(athlete.get("shortName", ""))) != key:
                    continue
                player["espn_id"] = str(athlete["id"])
                player["age"] = int(athlete.get("age", 0) or 0)
                player["nationality"] = str(athlete.get("citizenship") or "")
                player["date_of_birth"] = str(athlete.get("dateOfBirth", ""))[:10]
                full_name = sanitize_full_name(str(
                    athlete.get("fullName") or athlete.get("displayName")
                    or player["name"])) or str(player["name"])
                player["espn_full_name"] = full_name
                player["full_name"] = full_name
                matched.append((player, str(athlete["id"])))
                break

    def pull(item: tuple[dict, str]) -> tuple[dict, dict]:
        player, athlete_id = item
        return player, _player_stats(competition_id, athlete_id, season)

    with ThreadPoolExecutor(max_workers=6) as pool:
        for player, stats in pool.map(pull, matched):
            s = stats["season"]
            if s["matches"] > 0:
                season_stats.append({
                    "player_id": player["id"], "competition_id": competition_id,
                    "season_label": snapshot["season_label"], **s,
                })
            c = stats["career"]
            if c["matches"] > 0:
                career_stats.append({"player_id": player["id"], **c})

    others = [r for r in snapshot.get("season_stats", [])
              if str(r.get("competition_id", "PL")) != competition_id]
    snapshot["season_stats"] = others + sorted(
        season_stats, key=lambda r: (-r["goals"], -r["assists"], r["player_id"]))
    kept = {str(c["player_id"]) for c in career_stats}
    snapshot["career"] = [c for c in snapshot.get("career", []) if str(c["player_id"]) not in kept] + career_stats


# --------------------------------------------------------------------- seed --


def _rgb(hex_text: str) -> tuple[int, int, int]:
    text = (hex_text or "888888").strip().lstrip("#")
    if len(text) != 6:
        text = "888888"
    return int(text[0:2], 16), int(text[2:4], 16), int(text[4:6], 16)


def _hex(rgb: tuple[float, float, float]) -> str:
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(v))) for v in rgb)


def _shade(hex_text: str, factor: float) -> str:
    r, g, b = _rgb(hex_text)
    return _hex((r * factor, g * factor, b * factor))


def _ink(hex_text: str) -> str:
    r, g, b = _rgb(hex_text)
    return "#121212" if (0.299 * r + 0.587 * g + 0.114 * b) > 150 else "#ffffff"


def _jitter(text: str, span: int) -> int:
    digest = hashlib.sha1(text.encode("utf-8")).digest()
    return int(digest[0]) % (span * 2 + 1) - span


def _clamp(value: float, low: int = 35, high: int = 93) -> int:
    return max(low, min(high, int(round(value))))


def _wobble(text: str) -> int:
    return _jitter(text, 3)


## The card bar a face name prints under: pace -> PAC, and so on.
FACE_KEYS = {
    "pace": "pac", "shooting": "sho", "passing": "pas",
    "dribbling": "dri", "defending": "def", "physic": "phy",
}


def _card_from_subs(subs: dict[str, int], role: str, intl_rep: int = 1) -> dict:
    """The card a sub-stat sheet prints: overall, face bars and keeper bars."""
    card = fc_ratings.card_of(subs, role, intl_rep)
    out = {"ovr": card["ovr"], "gk": card["gk"]}
    for face, key in FACE_KEYS.items():
        out[key] = card.get(face, 0)
    return out


def _attributes(club_base: float, role: str, name: str) -> dict:
    """A card for a player the sheet does not carry.

    The sub-stat sheet is synthesized from the role profile and the club's
    strength, then walked through the same derive path a scraped player takes,
    so no surface can tell the two apart.
    """
    subs = fc_ratings.synthesize(club_base, role, _wobble(name))
    return _card_from_subs(subs, role)


def _role_for(group: str, counts: dict[str, int]) -> str:
    """The role in this player's line that the squad has fewest of."""
    options = GROUP_ROLES.get(group, ["CAM"])
    return min(options, key=lambda role: (counts.get(role, 0), ROLE_ORDER.index(role)))


def _ground(competition_id: str, season: int, team: dict, abbr: str,
            rank: int, size: int) -> tuple[str, str, int]:
    """The ground a seeded club ships: name, city and capacity.

    A hand-authored VENUES entry wins; otherwise ESPN's own venue for the season
    supplies the name and the city, and the capacity comes from the
    competition's band (ESPN publishes none for these leagues), stepped by
    league place and nudged per club so no two grounds read alike. A club ESPN
    knows no venue for keeps a synthetic name — the seed fills the gap rather
    than dropping the club.
    """
    if abbr in VENUES_BY_COMP.get(competition_id, {}):
        return VENUES_BY_COMP[competition_id][abbr]
    if abbr in VENUES:
        return VENUES[abbr]
    city = str(team.get("location", ""))
    spec = spec_for(competition_id)
    try:
        detail = get_json(
            f"{ESPN_CORE}/sports/soccer/leagues/{spec['espn']}/seasons/{season}"
            f"/teams/{team['id']}",
            missing_ok=True,
        )
    except SystemExit:
        detail = {}
    venue = detail.get("venue") or {}
    ground = str(venue.get("fullName") or "")
    city = str((venue.get("address") or {}).get("city") or city)
    if ground == "":
        ground = f"{team.get('location', team['displayName'])} Stadium"
    high, low = spec.get("capacity", (25000, 25000))
    span = float(high) - float(low)
    stepped = float(high) - float(rank - 1) * (span / float(max(size - 1, 1)))
    capacity = int(round(stepped / 500.0) * 500) + _jitter(abbr + competition_id, 1) * 500
    return ground, city, max(2000, min(int(high), capacity))


def _standing_entries(data: dict) -> list[tuple[dict, str]]:
    """Every standings entry under a league, paired with its zone label.

    A single-table league keeps one `children` node and the zone is ""; the
    Argentine pair splits its field into two `children` (Group A / Group B) and
    every entry carries its group's name, so the seed can write `zone`.
    """
    out: list[tuple[dict, str]] = []
    for child in data.get("children", []):
        zone = str(child.get("name", "")) if len(data.get("children", [])) > 1 else ""
        for entry in child.get("standings", {}).get("entries", []):
            out.append((entry, zone))
    return out


def seed_competition(competition_id: str, season: int, snapshot: dict) -> None:
    """Create a competition's clubs and squads from ESPN rosters."""
    spec = spec_for(competition_id)
    league = spec["espn"]
    data = get_json(f"https://site.api.espn.com/apis/v2/sports/soccer/{league}/standings?season={season}")
    pairs = _standing_entries(data)
    entries = [entry for entry, _zone in pairs]
    zone_of = {str(entry["team"]["id"]): zone for entry, zone in pairs}
    size = max(len(entries), 2)
    rank_of = {}
    for entry in entries:
        stats = {s["name"]: s.get("value") for s in entry["stats"] if s.get("value") is not None}
        rank_of[str(entry["team"]["id"])] = int(stats.get("rank", size))
    # Ids are minted before the roster fan-out: a club keeps the id it already
    # has, and new clubs are numbered in club-name order so a rebuild of the
    # same league mints the same suffixes.
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    club_of: dict[str, dict] = {}
    for entry in sorted(entries, key=lambda e: str(e["team"].get("displayName", ""))):
        team = entry["team"]
        abbr = shippable_abbr(competition_id, team["abbreviation"], team.get("id", ""))
        club_id = prior.get((abbr, str(team.get("displayName", "")))) \
            or club_id_for(competition_id, abbr, taken)
        taken.add(club_id)
        club_of[str(team["id"])] = {"id": club_id, "abbr": abbr}

    def build(entry: dict) -> dict:
        team = entry["team"]
        club_id = club_of[str(team["id"])]["id"]
        abbr = club_of[str(team["id"])]["abbr"]
        meta = get_json(f"{ESPN_SITE}/soccer/{league}/teams/{team['id']}").get("team", {})
        roster = get_json(
            f"{ESPN_SITE}/soccer/{league}/teams/{team['id']}/roster?season={season}"
        ).get("athletes", [])
        color = _hex(_rgb(meta.get("color", team.get("color", "888888"))))
        rank = rank_of.get(str(team["id"]), size)
        # Club strength runs from the top of the competition's own band down to
        # its bottom: the same 84-to-71 stretch the hand-authored squads occupy
        # for a league that names no band, and a down-stepping band for the
        # pyramid's lower tiers so a promoted side is the weakest club above.
        high, low = spec.get("strength", (84.0, 71.0))
        club_base = float(high) - float(rank - 1) * ((float(high) - float(low)) / float(size - 1))
        ground, city, capacity = _ground(competition_id, season, team, abbr, rank, size)
        players: list[dict] = []
        role_counts: dict[str, int] = {}
        for athlete in roster:
            name = str(athlete.get("shortName") or athlete.get("displayName") or "")
            if name == "":
                continue
            group = str((athlete.get("position") or {}).get("abbreviation", "M"))
            role = _role_for(group, role_counts)
            role_counts[role] = role_counts.get(role, 0) + 1
            attrs = _attributes(club_base, role, name + club_id)
            height = athlete.get("height")
            cm = int(round(float(height) * 2.54)) if height else 180
            full_name = sanitize_full_name(str(
                athlete.get("fullName") or athlete.get("displayName") or name)) or name
            player = {
                "id": "", "name": name, "full_name": full_name,
                "espn_full_name": full_name,
                "number": int(str(athlete.get("jersey") or 0).replace("'", "") or 0) or len(players) + 1,
                "role": role, "pos": role,
                **{k: attrs[k] for k in PLAYER_ATTRS},
                "height": max(160, min(210, cm)),
                "squad": "starter" if len(players) < 11 else "bench",
                "espn_id": str(athlete.get("id", "")),
                "age": int(athlete.get("age", 0) or 0),
                "nationality": str(athlete.get("citizenship") or ""),
                "date_of_birth": str(athlete.get("dateOfBirth", ""))[:10],
            }
            if role == "GK":
                player["gk"] = attrs["gk"]
            players.append(player)
        # ESPN lists keepers first; pick one body per formation slot so the XI
        # really covers all eleven roles, then order the sheet by line.
        rank_role = {role: i for i, role in enumerate(ROLE_ORDER)}
        used: set[int] = set()
        for role in ROLE_ORDER:
            pool = [i for i, p in enumerate(players) if p["role"] == role and i not in used]
            if pool:
                used.add(max(pool, key=lambda i: players[i]["ovr"]))
            elif len(used) < 11:
                rest = [i for i in range(len(players)) if i not in used]
                if rest:
                    used.add(max(rest, key=lambda i: players[i]["ovr"]))
        for i, player in enumerate(players):
            player["squad"] = "starter" if i in used else "bench"
        players.sort(key=lambda p: (
            0 if p["squad"] == "starter" else 1,
            rank_role.get(p["role"], 99), -p["ovr"]))
        # A shirt list, not the whole roster: the XI plus fifteen cover every
        # line, and an ESPN roster of 34 leaves room for the bench.
        players = players[:26]
        strength = float(rank)
        profile = 1.0 - (strength - 1.0) / float(size - 1)
        style = {
            "possession": round(0.44 + 0.24 * profile, 2),
            "tempo": round(0.48 + 0.12 * profile, 2),
            "press": round(0.46 + 0.24 * profile, 2),
            "line": round(0.50 + 0.14 * profile, 2),
            "width": 0.58, "directness": round(0.62 - 0.16 * profile, 2),
            "crossing": 0.52, "aggression": round(0.48 + 0.10 * (1.0 - profile), 2),
        }
        return {
            "id": club_id, "competition_id": competition_id,
            "country": club_country(competition_id, abbr),
            "name": team["displayName"], "short": team.get("shortDisplayName", team["displayName"]),
            "abbr": abbr, "nickname": meta.get("nickname", ""),
            "manager": GERMAN_MANAGERS.get(competition_id, {}).get(abbr)
            or (MANAGERS.get(abbr, "") if competition_id == "LL" else "")
            # ESPN publishes no current coach for the tiers below the top
            # flights (its roster coach list is a club's history, not a
            # touchline today), so the seed ships a role, never an invented
            # name: the briefing reads THE MANAGER until the source carries one.
            or "The Manager",
            "stadium": ground, "city": city, "capacity": int(capacity),
            "formation": "4-2-3-1", "color": color,
            "color_dark": _shade(color, 0.65), "color_light": _shade(color, 1.35),
            "shorts": "#ffffff", "gk_color": "#1a1a1a", "text": _ink(color),
            "style": style, "players": players,
            "reserve_of": "",
            "zone": zone_of.get(str(team["id"]), ""),
        }

    with ThreadPoolExecutor(max_workers=4) as pool:
        seeded = list(pool.map(build, entries))
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    # Player ids are minted after the roster fan-out, in club-name order, so
    # every athlete gets one UUID for the whole snapshot.
    taken_players = {str(p["id"]) for c in kept for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    for club in sorted(seeded, key=lambda c: str(c["name"])):
        for player in club["players"]:
            player["id"] = player_id_for(
                str(player.get("espn_id", "")), str(club["name"]),
                str(player["name"]), taken_players)
            taken_players.add(player["id"])
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))


def reserve_senior(snapshot: dict, competition_id: str, abbr: str, club_id: str) -> str:
    """The senior club a reserve side belongs to, or '' when it is a senior side.

    The seed is the only surface that knows a filial: the season reads the flag
    and never guesses one from a name. The senior sits in the tier above, so a
    club of the same competition that happens to print the same abbreviation is
    not it.
    """
    want = RESERVE_OF.get(competition_id, {}).get(abbr, "")
    if not want:
        return ""
    same = [c for c in snapshot.get("clubs", [])
            if str(c.get("abbr", "")) == want and str(c.get("id", "")) != club_id
            and not int(c.get("stub", 0))]
    country = club_country(competition_id, abbr)
    local = [c for c in same if str(c.get("country", "")) == country]
    above = [c for c in (local or same) if str(c.get("competition_id", "")) != competition_id]
    for club in above or local or same:
        return str(club["id"])
    return ""


def _spain_lower_rows(competition_id: str) -> list[tuple[str, tuple]]:
    """(group label, (display name, abbr, city, stadium, capacity)) rows."""
    groups = PRIMERA_FEDERACION if competition_id == "LL3" else SEGUNDA_FEDERACION
    return [(group, row) for group, rows in groups.items() for row in rows]


def _spain_lower_squad(competition_id: str, name: str, rank: int, size: int) -> list[dict]:
    """A synthesised squad for a tier-3/4 club, priced off the club's league place.

    ESPN publishes no roster for these tiers and no alternate source ships one,
    so — exactly as a cup stub does — the club is an identity and a rating band:
    the top of the group is the strongest side in the competition's band and the
    bottom is the weakest, and the eleven/twenty-six are drawn from the Spanish
    name pool with the shared card deriver.
    """
    high, low = spec_for(competition_id).get("strength", (62.0, 52.0))
    base = float(high) - float(rank - 1) * ((float(high) - float(low)) / float(max(size - 1, 1)))
    band = int(round(base))
    return _stub_squad("Spain", name, band)


def seed_spanish_lower(competition_id: str, snapshot: dict) -> None:
    """Seed a tier-3/4 Spanish competition from the Wikipedia club identities.

    No ESPN league exists for Primera or Segunda Federación, so the clubs are
    the real 2026-27 identities `tools/seed/spain_lower_seed.py` carries (name,
    ground, group) and the squads are synthesised like a cup stub's. Table rows
    start level and fixtures are a full double round robin inside each group, so
    `verify` sees a complete field. A filial ships `reserve_of`, the senior
    club's id.
    """
    spec = spec_for(competition_id)
    rows = _spain_lower_rows(competition_id)
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    groups = spec["rules"].get("groups", 1)
    size = max(len(rows) // groups, 1)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for group, (name, abbr, city, stadium, capacity) in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        players = _spain_lower_squad(competition_id, name, rank, len(rows))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": "Spain",
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": group,
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def _seed_lower_table_and_fixtures(competition_id: str, snapshot: dict,
                                   clubs: list[dict]) -> None:
    others = [r for r in snapshot.get("table", [])
              if str(r.get("competition_id", "PL")) != competition_id]
    table_rows: list[dict] = []
    for i, club in enumerate(clubs):
        table_rows.append({
            "club_id": str(club["id"]), "competition_id": competition_id,
            "position": i + 1, "played": 0, "won": 0, "drawn": 0, "lost": 0,
            "gf": 0, "ga": 0, "points": 0,
        })
    snapshot["table"] = others + table_rows
    by_group: dict[str, list[str]] = {}
    for club in clubs:
        by_group.setdefault(str(club.get("zone", "")), []).append(str(club["id"]))
    fixtures = build_fixtures_offline(competition_id, by_group,
                                       spec_for(competition_id)["rules"])
    kept_fx = [fx for fx in snapshot.get("fixtures", [])
               if str(fx.get("competition_id", "PL")) != competition_id]
    snapshot["fixtures"] = kept_fx + fixtures


def _italy_lower_rows(competition_id: str) -> list[tuple[str, tuple]]:
    """(group label, (display name, abbr, city, stadium, capacity, region)) rows."""
    groups = SERIE_C if competition_id == "SC3" else SERIE_D
    return [(group, row) for group, rows in groups.items() for row in rows]


def seed_italian_lower(competition_id: str, snapshot: dict) -> None:
    """Seed Serie C or Serie D from the curated Italian lower-tier identities.

    No usable ESPN 2026/27 field exists for either tier, so the clubs are the
    identities `tools/seed/italy_lower_seed.py` carries (name, ground, group,
    region) and the squads are synthesised like a cup stub's. Table rows start
    level and fixtures are a full double round robin inside each group, so
    `verify` sees a complete field. The four Serie A U23 sides ship
    `reserve_of` pointing at their Serie A parent, and SD also carries four
    inactive reserve stubs for an expelled U23 side.
    """
    spec = spec_for(competition_id)
    rows = _italy_lower_rows(competition_id)
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    high, low = spec.get("strength", (66.0, 56.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", [])
                     for p in c.get("players", []) if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for group, (name, abbr, city, stadium, capacity, region) in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        players = _stub_squad("Italy", name, int(round(base)))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": "Italy",
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": group, "region": region,
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    reserves: list[dict] = []
    if competition_id == "SD":
        for name, abbr, city, stadium, capacity, region in SD_RESERVE_STUBS:
            club_id = (prior.get((abbr, name))
                       or club_id_for(competition_id, abbr, taken))
            taken.add(club_id)
            digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
            h = int(digest[:8], 16)
            color = STUB_COLORS[h % len(STUB_COLORS)]
            style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
            players = _stub_squad("Italy", name, int(round(float(low))))
            for p in players:
                minted = player_id_for("", name, str(p["name"]), taken_players)
                p["id"] = minted
                taken_players.add(minted)
            reserves.append({
                "id": club_id, "competition_id": competition_id, "country": "Italy",
                "name": name, "short": city, "abbr": abbr, "nickname": "",
                "manager": "The Manager", "stadium": stadium, "city": city,
                "capacity": int(capacity), "formation": "4-2-3-1",
                "color": color, "color_dark": _shade(color, 0.65),
                "color_light": _shade(color, 1.35), "shorts": "#ffffff",
                "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
                "players": players, "reserve_of": "", "zone": "", "region": region,
                "stub": 1, "tier": 4,
                "preferred_formation": DEFAULT_FORMATION,
                "second_formation": "", "formation_source": "stub",
                "formation_profile": {},
            })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded + reserves
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def seed_portugal_lower(competition_id: str, snapshot: dict) -> None:
    """Seed Liga Portugal 2 from the curated 2026/27 snapshot.

    ESPN publishes no `por.2`, so the clubs are the real identities
    `tools/seed/portugal_seed.py` carries (name, ground, capacity) and the
    squads are synthesised like a cup stub's. Table rows start level and the
    fixtures are a 34-round double round robin, so `verify` sees a complete
    field. Benfica B and Porto B ship `reserve_of` pointing at their Liga
    Portugal 1 seniors, and the season refuses them a promotion place.
    """
    spec = spec_for(competition_id)
    rows = PORTUGAL_LP2
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    high, low = spec.get("strength", (70.0, 58.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for name, abbr, city, stadium, capacity in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        players = _stub_squad("Portugal", name, int(round(base)))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": "Portugal",
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": "",
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def seed_belgium_lower(competition_id: str, snapshot: dict) -> None:
    """Seed the Belgian Pro League or Challenger Pro League from curated rows.

    ESPN publishes no usable `bel.1` / `bel.2` feed for this window, so the
    clubs are the real identities `tools/seed/belgium_seed.py` carries (name,
    ground, capacity) and the squads are synthesised like a cup stub's. Table
    rows start level and the fixtures are a full double round robin, so `verify`
    sees a complete field. The four Challenger U23 sides ship `reserve_of`
    pointing at their Pro League seniors; the season refuses them a promotion or
    play-off place and keeps them out of the Croky Cup.
    """
    spec = spec_for(competition_id)
    rows = BELGIUM_JP if competition_id == "JP" else BELGIUM_CPL
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    high, low = spec.get("strength", (70.0, 58.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for name, abbr, city, stadium, capacity in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        players = _stub_squad("Belgium", name, int(round(base)))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": "Belgium",
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": "",
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def seed_turkey_lower(competition_id: str, snapshot: dict) -> None:
    """Seed the Turkish Super Lig or 1. Lig from curated rows.

    ESPN publishes `tur.1` but no usable `tur.2` field for this window, so both
    tiers ship the identities `tools/seed/turkey_seed.py` carries (name, ground,
    capacity) and synthesised squads like a cup stub's. Table rows start level
    and the fixtures are a full double round robin, so `verify` sees a complete
    field. There are no reserve sides in the playable Turkish pyramid.
    """
    spec = spec_for(competition_id)
    rows = TURKEY_TSL if competition_id == "TSL" else TURKEY_TL1
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    high, low = spec.get("strength", (70.0, 58.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for name, abbr, city, stadium, capacity in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        players = _stub_squad("Turkey", name, int(round(base)))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": "Turkey",
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": "",
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def _espn_roster_players(roster: list, club_base: int, club_id: str,
                         rank: dict | None = None) -> list[dict]:
    players: list[dict] = []
    role_counts: dict[str, int] = {}
    for athlete in roster:
        name = str(athlete.get("shortName") or athlete.get("displayName") or "")
        if name == "":
            continue
        group = str((athlete.get("position") or {}).get("abbreviation", "M"))
        role = _role_for(group, role_counts)
        role_counts[role] = role_counts.get(role, 0) + 1
        attrs = _attributes(float(club_base), role, name + club_id)
        height = athlete.get("height")
        cm = int(round(float(height) * 2.54)) if height else 180
        full_name = sanitize_full_name(str(
            athlete.get("longName") or athlete.get("fullName")
            or athlete.get("displayName") or "")) or name
        player = {
            "id": "", "name": name, "full_name": full_name,
            "number": int(str(athlete.get("jersey") or 0).replace("'", "") or 0) or len(players) + 1,
            "role": role, "pos": role,
            **{k: attrs[k] for k in PLAYER_ATTRS},
            "height": max(160, min(210, cm)),
            "squad": "starter" if len(players) < 11 else "bench",
            "espn_id": str(athlete.get("id", "")),
            "age": int(athlete.get("age", 0) or 0),
            "nationality": str(athlete.get("citizenship") or ""),
            "date_of_birth": str(athlete.get("dateOfBirth", ""))[:10],
            "ratings_matched": 0,
        }
        if athlete.get("fullName"):
            player["espn_full_name"] = full_name
        if role == "GK":
            player["gk"] = attrs["gk"]
        players.append(player)
    if not players:
        return []
    rank_role = {role: i for i, role in enumerate(ROLE_ORDER)}
    score = {i: (rank or {}).get(str(p["name"]), p["ovr"]) for i, p in enumerate(players)}
    used: set[int] = set()
    for role in ROLE_ORDER:
        pool = [i for i, p in enumerate(players) if p["role"] == role and i not in used]
        if pool:
            used.add(max(pool, key=lambda i: score[i]))
        elif len(used) < 11:
            rest = [i for i in range(len(players)) if i not in used]
            if rest:
                used.add(max(rest, key=lambda i: score[i]))
    for i, player in enumerate(players):
        player["squad"] = "starter" if i in used else "bench"
    players.sort(key=lambda p: (
        0 if p["squad"] == "starter" else 1,
        rank_role.get(p["role"], 99), -(rank or {}).get(str(p["name"]), p["ovr"])))
    return players[:26]


def _assign_fixture_rounds(fixtures: list[dict], per_round: int = 7) -> None:
    pairs: dict[tuple[str, str], list[dict]] = {}
    for fx in fixtures:
        key = tuple(sorted([str(fx["home"]), str(fx["away"])]))
        pairs.setdefault(key, []).append(fx)
    ## A-League Men pairs meet a third time (DR-20261222-03), so every meeting
    ## gets its own pass rather than only the double round robin's two.
    legs = max((len(games) for games in pairs.values()), default=2)
    halves: list[list[dict]] = [[] for _ in range(max(legs, 2))]
    for key in sorted(pairs):
        games = sorted(pairs[key], key=lambda f: (str(f.get("kickoff", "")), str(f.get("id", ""))))
        for i, fx in enumerate(games):
            halves[i].append(fx)
    round_no = 0
    for half in halves:
        remaining = list(half)
        while remaining:
            remaining.sort(key=lambda f: (str(f.get("kickoff", "")), str(f.get("id", ""))))
            seed_fx = remaining.pop(0)
            used = {str(seed_fx["home"]), str(seed_fx["away"])}
            selected = [seed_fx]
            while len(selected) < per_round:
                pick = None
                for idx, fx in enumerate(remaining):
                    if str(fx["home"]) not in used and str(fx["away"]) not in used:
                        pick = idx
                        break
                if pick is None:
                    break
                picked = remaining.pop(pick)
                used.add(str(picked["home"]))
                used.add(str(picked["away"]))
                selected.append(picked)
            round_no += 1
            for fx in selected:
                fx["matchday"] = round_no


def seed_greece_espn(competition_id: str, season: int, snapshot: dict) -> bool:
    return seed_espn_curated(competition_id, season, snapshot, GREECE_GSL,
                             GREECE_ESPN_ALIASES, "Greece")


def seed_espn_curated(competition_id: str, season: int, snapshot: dict, rows: list,
                      aliases: dict, country: str) -> bool:
    """Seed a curated top flight from ESPN squads, table and fixtures.

    The curated rows own identity (name, ground, capacity); ESPN supplies the
    real squads and, when every club resolves, the table and the fixtures. A
    club ESPN cannot place keeps a synthesised squad, and a short ESPN field
    falls back to a level table and an offline double round robin.
    """
    spec = spec_for(competition_id)
    league = str(spec.get("espn", ""))
    if league == "":
        return False
    try:
        data = get_json(
            f"https://site.api.espn.com/apis/v2/sports/soccer/{league}/standings?season={season}")
        entries = [entry for entry, _zone in _standing_entries(data)]
        if not entries:
            return False
        by_name: dict[str, dict] = {}
        for entry in entries:
            display = str(entry["team"].get("displayName", ""))
            by_name[slug(aliases.get(display, display))] = entry
        in_table = set(by_name)
        if any(slug(row[0]) not in by_name for row in rows):
            for team in _espn_league_teams(league, season):
                display = str(team.get("displayName", ""))
                by_name.setdefault(slug(aliases.get(display, display)), {"team": team})
        rosters: dict[str, list] = {}
        for row in rows:
            entry = by_name.get(slug(row[0]))
            if entry is None:
                continue
            team_id = str(entry["team"]["id"])
            roster = get_json(
                f"{ESPN_SITE}/soccer/{league}/teams/{team_id}/roster?season={season}",
                missing_ok=True)
            rosters[team_id] = roster.get("athletes", [])
    except SystemExit:
        return False
    high, low = spec.get("strength", (76.0, 62.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    espn_ids: dict[str, str] = {}
    rank = 0
    for name, abbr, city, stadium, capacity in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        entry = by_name.get(slug(name))
        players: list[dict] = []
        if entry is not None:
            team_id = str(entry["team"]["id"])
            roster = rosters.get(team_id, [])
            if roster:
                players = _espn_roster_players(roster, int(round(base)), club_id)
                espn_ids[team_id] = club_id
        if not players:
            players = _stub_squad(country, name, int(round(base)))
        for p in players:
            minted = player_id_for(str(p.get("espn_id", "")), name, str(p["name"]),
                                   taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": country,
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": "",
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    if len(espn_ids) != size or any(slug(row[0]) not in in_table for row in rows):
        _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)
        return True
    rows: list[dict] = []
    for entry in entries:
        club_id = espn_ids.get(str(entry["team"]["id"]))
        if club_id is None:
            continue
        stats = {s["name"]: s.get("value") for s in entry["stats"] if s.get("value") is not None}
        rows.append({
            "club_id": club_id, "competition_id": competition_id,
            "position": int(stats.get("rank", 0)),
            "played": int(stats.get("gamesPlayed", 0)),
            "won": int(stats.get("wins", 0)),
            "drawn": int(stats.get("ties", 0)),
            "lost": int(stats.get("losses", 0)),
            "gf": int(stats.get("pointsFor", 0)),
            "ga": int(stats.get("pointsAgainst", 0)),
            "points": int(stats.get("points", 0)),
        })
    others = [r for r in snapshot.get("table", [])
              if str(r.get("competition_id", "PL")) != competition_id]
    snapshot["table"] = others + sorted(rows, key=lambda r: r["position"])
    fixtures = fetch_fixtures(competition_id, season, espn_ids)
    if len(fixtures) != seed_fixture_count(competition_id, size):
        _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)
        return True
    _assign_fixture_rounds(fixtures, max(size // 2, 1))
    other_fixtures = [fx for fx in snapshot.get("fixtures", [])
                      if str(fx.get("competition_id", "PL")) != competition_id]
    snapshot["fixtures"] = other_fixtures + fixtures
    return True


def seed_greece_lower(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed Super League 1 or Super League 2 from curated rows.

    Super League 1 prefers ESPN `gre.1` squads, table and fixtures (the Big Four
    cards map to `data/fc_sheet.csv` in the ratings pass) and falls back to the
    curated 2026/27 snapshot when ESPN is unavailable. Super League 2 ships the
    curated identities `tools/seed/greece_seed.py` carries (name, ground,
    capacity) and synthesised squads like a cup stub's. Table rows start level
    and the fixtures are a full double round robin, so `verify` sees a complete
    field. GSL2 ships three reserve sides linked by `reserve_of`.
    """
    if competition_id == "GSL" and seed_greece_espn(competition_id, season, snapshot):
        return
    spec = spec_for(competition_id)
    rows = GREECE_GSL if competition_id == "GSL" else GREECE_GSL2
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    high, low = spec.get("strength", (70.0, 58.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for name, abbr, city, stadium, capacity in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        players = _stub_squad("Greece", name, int(round(base)))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": "Greece",
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": "",
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def _seed_curated_rows(competition_id: str, snapshot: dict, rows: list,
                       country: str) -> None:
    """Seed one tier from curated (name, abbr, city, stadium, capacity) rows.

    Squads are synthesised like a cup stub's, table rows start level and the
    fixtures are a full double round robin, so `verify` sees a complete field.
    """
    spec = spec_for(competition_id)
    if not rows:
        raise SystemExit(f"{competition_id} has no authored club rows")
    high, low = spec.get("strength", (70.0, 58.0))
    size = len(rows)
    taken = {str(c["id"]) for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) != competition_id}
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    prior = {(str(c.get("abbr", "")), str(c.get("name", ""))): str(c["id"])
             for c in snapshot.get("clubs", [])
             if str(c.get("competition_id", "PL")) == competition_id
             and CLUB_ID_RE.match(str(c.get("id", "")))}
    seeded: list[dict] = []
    rank = 0
    for name, abbr, city, stadium, capacity in rows:
        club_id = (prior.get((abbr, name))
                   or club_id_for(competition_id, abbr, taken))
        taken.add(club_id)
        rank += 1
        digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
        h = int(digest[:8], 16)
        color = STUB_COLORS[h % len(STUB_COLORS)]
        style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
        base = float(high) - float(rank - 1) * ((float(high) - float(low))
                                                / float(max(size - 1, 1)))
        players = _stub_squad(country, name, int(round(base)))
        for p in players:
            minted = player_id_for("", name, str(p["name"]), taken_players)
            p["id"] = minted
            taken_players.add(minted)
        seeded.append({
            "id": club_id, "competition_id": competition_id, "country": country,
            "name": name, "short": city, "abbr": abbr, "nickname": "",
            "manager": "The Manager", "stadium": stadium, "city": city,
            "capacity": int(capacity), "formation": "4-2-3-1",
            "color": color, "color_dark": _shade(color, 0.65),
            "color_light": _shade(color, 1.35), "shorts": "#ffffff",
            "gk_color": "#1a1a1a", "text": _ink(color), "style": style,
            "players": players, "reserve_of": "", "zone": "",
            "preferred_formation": DEFAULT_FORMATION,
            "second_formation": "", "formation_source": "stub",
            "formation_profile": {},
        })
    kept = [c for c in snapshot.get("clubs", [])
            if str(c.get("competition_id", "PL")) != competition_id]
    snapshot["clubs"] = kept + seeded
    for club in seeded:
        club["reserve_of"] = reserve_senior(snapshot, competition_id, str(club["abbr"]),
                                            str(club["id"]))
    _seed_lower_table_and_fixtures(competition_id, snapshot, seeded)


def seed_czech_lower(competition_id: str, snapshot: dict) -> None:
    """Seed Chance Liga or Chance Národní Liga from curated rows.

    ESPN publishes `cze.1` but no usable second-tier field for this window, so
    both tiers ship the identities `tools/seed/czech_seed.py` carries (name,
    ground, capacity) and synthesised squads like a cup stub's. Table rows start
    level and the fixtures are a full double round robin, so `verify` sees a
    complete field. CZ2 ships two reserve sides linked by `reserve_of`. Chance
    Liga only seeds its 30-matchday regular season; the MD 30 split rounds land
    at runtime from the locked table (`split_bands`).
    """
    rows = CZECH_CZ1 if competition_id == "CZ1" else CZECH_CZ2
    _seed_curated_rows(competition_id, snapshot, rows, "Czechia")


def seed_norway_lower(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed Eliteserien or OBOS-ligaen on the March-November calendar year.

    Eliteserien prefers ESPN `nor.1` squads, the completed 2026 table and its
    240 fixtures (the cards map to `data/fc_sheet.csv` in the ratings pass) and
    falls back to the curated rows in `tools/seed/norway_seed.py`. OBOS-ligaen
    always ships curated: ESPN has no usable `nor.2`. Neither tier carries a
    reserve side.
    """
    if competition_id == "ELS" and seed_espn_curated(
            competition_id, season, snapshot, NORWAY_ELS, NORWAY_ESPN_ALIASES, "Norway"):
        return
    rows = NORWAY_ELS if competition_id == "ELS" else NORWAY_OBO
    _seed_curated_rows(competition_id, snapshot, rows, "Norway")

def seed_austria_lower(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed the Austrian Bundesliga or the 2. Liga.

    The Bundesliga prefers ESPN `aut.1` squads, table and fixtures and falls back
    to the curated rows `tools/seed/austria_seed.py` carries; it only seeds its
    22-matchday regular season, the MD 22 split rounds land at runtime. The
    2. Liga is curated, with FC Liefering, Rapid Wien II, Sturm Graz II and
    Austria Wien II linked by `reserve_of`.
    """
    if competition_id == "ABL" and seed_espn_curated(
            competition_id, season, snapshot, AUSTRIA_ABL, AUSTRIA_ESPN_ALIASES, "Austria"):
        return
    rows = AUSTRIA_ABL if competition_id == "ABL" else AUSTRIA_AL2
    _seed_curated_rows(competition_id, snapshot, rows, "Austria")


def seed_poland_lower(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed Ekstraklasa or I liga.

    Ekstraklasa prefers ESPN `pol.1` squads, table and fixtures and falls back
    to the curated rows `tools/seed/poland_seed.py` carries. I liga is curated
    with no reserve B-teams.
    """
    if competition_id == "EKS" and seed_espn_curated(
            competition_id, season, snapshot, POLAND_EKS, POLAND_ESPN_ALIASES, "Poland"):
        return
    rows = POLAND_EKS if competition_id == "EKS" else POLAND_PL1
    _seed_curated_rows(competition_id, snapshot, rows, "Poland")


def _espn_league_teams(league: str, season: int) -> list[dict]:
    """ESPN's full team list for a league, for fields its standings split."""
    data = get_json(f"{ESPN_SITE}/soccer/{league}/teams?season={season}", missing_ok=True)
    teams: list[dict] = []
    for sport in data.get("sports", []):
        for lg in sport.get("leagues", []):
            teams += [t["team"] for t in lg.get("teams", []) if "team" in t]
    return teams


def seed_south_america(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed a Colombian, Uruguayan, Ecuadorian or Chilean tier.

    The first tiers prefer ESPN squads, table and fixtures and fall back to the
    curated rows `tools/seed/south_america_seed.py` carries; the second tiers
    always ship curated with synthesised squads.
    """
    country, rows = SA_TIERS[competition_id]
    _drop_conmebol_stubs(snapshot, {FIFA_COUNTRY[country]})
    if competition_id in SA_FIRST_TIERS and seed_espn_curated(
            competition_id, season, snapshot, rows, SA_ESPN_ALIASES.get(country, {}), country):
        _default_nationality(snapshot, competition_id, country)
        return
    _seed_curated_rows(competition_id, snapshot, rows, country)


def _default_nationality(snapshot: dict, competition_id: str, country: str) -> None:
    """ESPN leaves most domestic players' citizenship blank in these leagues."""
    for club in comp_clubs(snapshot, competition_id):
        for player in club.get("players", []):
            if str(player.get("nationality", "") or "").strip() in ("", STATELESS):
                player["nationality"] = country


def _drop_conmebol_stubs(snapshot: dict, regions: set[str]) -> None:
    """Remove the continental stubs of associations that now ship real clubs."""
    snapshot["clubs"] = [c for c in snapshot["clubs"]
                         if not (c.get("conmebol_slot") and str(c.get("region", "")) in regions)]


def seed_australia(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed A-League Men.

    Prefers ESPN `aus.1` squads, table and the real 156-match 2026/27 fixture
    list (the cards map to `data/fc_sheet.csv` in the ratings pass) and falls
    back to the curated rows in `tools/seed/australia_seed.py`. Wellington
    Phoenix and Auckland FC keep their New Zealand ids via `COUNTRY_BY_CLUB`.
    """
    if seed_espn_curated(competition_id, season, snapshot, AUSTRALIA_ALM,
                         AUSTRALIA_ESPN_ALIASES, "Australia"):
        return
    _seed_curated_rows(competition_id, snapshot, AUSTRALIA_ALM, "Australia")


def seed_japan(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed J1 League or J2 League.

    J1 prefers ESPN `jpn.1` squads, table and the 380 fixtures from August
    (`ESPN_FIXTURES_FROM` drops the spring bridge season ESPN files under the
    same year) and falls back to the curated rows in `tools/seed/japan_seed.py`.
    The FC sheet carries no J.League cards, so every ESPN player keeps the
    league's own band as `club_base`. J2 is curated: ESPN has no `jpn.2`.
    """
    rows = JAPAN_J1L if competition_id == "J1L" else JAPAN_J2L
    if competition_id == "J1L" and seed_espn_curated(
            competition_id, season, snapshot, rows, JAPAN_ESPN_ALIASES, "Japan"):
        _default_nationality(snapshot, competition_id, "Japan")
        high, low = spec_for(competition_id).get("strength", (73.0, 65.0))
        rank = {str(row[0]): i for i, row in enumerate(rows)}
        step = (float(high) - float(low)) / float(max(len(rows) - 1, 1))
        for club in comp_clubs(snapshot, competition_id):
            base = float(round(float(high) - step * rank.get(str(club["name"]), len(rows) - 1)))
            for player in club.get("players", []):
                if not player.get("club_base"):
                    player["club_base"] = base
        return
    _seed_curated_rows(competition_id, snapshot, rows, "Japan")


SHEET_GROUPS = {"GK": "G", "CB": "D", "LB": "D", "RB": "D", "LWB": "D", "RWB": "D",
                "CDM": "M", "CM": "M", "CAM": "M", "LM": "M", "RM": "M",
                "LW": "F", "RW": "F", "CF": "F", "ST": "F"}


def _sheet_squad(sheet: list[dict], sheet_club: str, club_base: int, club_id: str,
                 nationality: dict, default: str, on: str) -> list[dict]:
    """A curated club's squad read from its own rows of the ratings sheet.

    Up to three keepers and the best outfielders make 26; each keeps the
    sheet's printed name and birthday, so the ratings pass maps every card,
    and the default eleven is the best sheet overall per role.
    """
    rows = [r for r in sheet if str(r.get("club_name") or "").strip() == sheet_club]
    rows.sort(key=lambda r: -(_sheet_int(r, "overall") or 0))

    def group(row: dict) -> str:
        first = str(row.get("player_positions") or "").split(",")[0].strip().upper()
        return SHEET_GROUPS.get(first, "M")

    keepers = [r for r in rows if group(r) == "G"][:3]
    picked = keepers + [r for r in rows if group(r) != "G"][:26 - len(keepers)]
    athletes: list[dict] = []
    rank: dict[str, int] = {}
    for i, row in enumerate(picked):
        name = str(row.get("short_name") or "").strip()
        dob = str(row.get("dob") or "").strip()
        rank[name] = _sheet_int(row, "overall") or 0
        athletes.append({
            "shortName": name, "id": "", "jersey": i + 1,
            "longName": sanitize_full_name(str(row.get("long_name") or "")) or name,
            "position": {"abbreviation": group(row)},
            "citizenship": nationality.get(str(row.get("long_name") or "").strip(), default),
            "dateOfBirth": dob,
            "age": (int(on[:4]) - int(dob[:4]) - (1 if dob[5:] > on[5:] else 0)) if dob else 0,
        })
    return _espn_roster_players(athletes, club_base, club_id, rank)


def seed_korea(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed K League 1 or K League 2 from curated rows and sheet squads.

    ESPN has no K League feed. Identities come from `tools/seed/korea_seed.py`;
    a club the EA FC 26 sheet carries (`SHEET_CLUBS`) reads its real squad from
    the sheet so the ratings pass maps every card, the rest stay synthesised.
    Fixtures are the triple round robin (K League 1 only to the MD 33 split).
    """
    rows = KOREA_KL1 if competition_id == "KL1" else KOREA_KL2
    _seed_curated_rows(competition_id, snapshot, rows, "South Korea")
    sheet = sheet_rows()
    on = str(spec_for(competition_id)["rules"]["season_start"])
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    high, low = spec_for(competition_id).get("strength", (70.0, 58.0))
    step = (float(high) - float(low)) / float(max(len(rows) - 1, 1))
    place = {str(row[0]): i for i, row in enumerate(rows)}
    for club in comp_clubs(snapshot, competition_id):
        sheet_club = KOREA_SHEET_CLUBS.get(str(club["name"]), "")
        if sheet_club == "":
            continue
        base = int(round(float(high) - step * place.get(str(club["name"]), len(rows) - 1)))
        players = _sheet_squad(sheet, sheet_club, base, str(club["id"]), KOREA_FOREIGN,
                               "South Korea", on)
        for p in players:
            p["id"] = player_id_for("", str(club["name"]), str(p["name"]), taken_players)
            taken_players.add(str(p["id"]))
            p["club_base"] = float(base)
        club["players"] = players


def seed_denmark(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed 3F Superliga or Betinia Liga from curated rows and sheet squads.

    ESPN's Danish feeds are not the agreed 2026/27 fields, so both tiers ship
    curated: identities come from `tools/seed/denmark_seed.py` and a club the EA
    FC 26 sheet carries (`SHEET_CLUBS`) reads its real squad from the sheet so
    the ratings pass maps every card; the rest stay synthesised. Fixtures are
    the 22-matchday double round robin before the MD 22 split.
    """
    rows = DENMARK_DSL if competition_id == "DSL" else DENMARK_DSL2
    _seed_curated_rows(competition_id, snapshot, rows, "Denmark")
    sheet = sheet_rows()
    on = str(spec_for(competition_id)["rules"]["season_start"])
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    high, low = spec_for(competition_id).get("strength", (74.0, 55.0))
    step = (float(high) - float(low)) / float(max(len(rows) - 1, 1))
    place = {str(row[0]): i for i, row in enumerate(rows)}
    for club in comp_clubs(snapshot, competition_id):
        sheet_club = DENMARK_SHEET_CLUBS.get(str(club["name"]), "")
        if sheet_club == "":
            continue
        base = int(round(float(high) - step * place.get(str(club["name"]), len(rows) - 1)))
        players = _sheet_squad(sheet, sheet_club, base, str(club["id"]), DENMARK_FOREIGN,
                               "Denmark", on)
        for p in players:
            p["id"] = player_id_for("", str(club["name"]), str(p["name"]), taken_players)
            taken_players.add(str(p["id"]))
            p["club_base"] = float(base)
        club["players"] = players


def seed_sweden(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed Allsvenskan or Superettan from curated rows and sheet squads.

    ESPN has no Swedish feed in the agreed window, so both tiers ship curated:
    identities come from `tools/seed/sweden_seed.py` and a club the EA FC 26
    sheet carries (`SHEET_CLUBS`) reads its real squad from the sheet so the
    ratings pass maps every card; the rest stay synthesised. Fixtures are the
    30-matchday double round robin on the April-November calendar year.
    """
    rows = SWEDEN_ASV if competition_id == "ASV" else SWEDEN_SUP
    _seed_curated_rows(competition_id, snapshot, rows, "Sweden")
    sheet = sheet_rows()
    on = str(spec_for(competition_id)["rules"]["season_start"])
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    high, low = spec_for(competition_id).get("strength", (73.0, 58.0))
    step = (float(high) - float(low)) / float(max(len(rows) - 1, 1))
    place = {str(row[0]): i for i, row in enumerate(rows)}
    for club in comp_clubs(snapshot, competition_id):
        sheet_club = SWEDEN_SHEET_CLUBS.get(str(club["name"]), "")
        if sheet_club == "":
            continue
        base = int(round(float(high) - step * place.get(str(club["name"]), len(rows) - 1)))
        players = _sheet_squad(sheet, sheet_club, base, str(club["id"]), {},
                               "Sweden", on)
        for p in players:
            p["id"] = player_id_for("", str(club["name"]), str(p["name"]), taken_players)
            taken_players.add(str(p["id"]))
            p["club_base"] = float(base)
        club["players"] = players


def seed_switzerland(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed Swiss Super League or Swiss Challenge League from curated rows.

    Both tiers ship curated identities from `tools/seed/switzerland_seed.py`: a
    Super League club the EA FC 26 sheet carries (`SHEET_CLUBS`) reads its real
    squad from the sheet so the ratings pass maps every card; the Challenge
    League clubs, including FC Vaduz (association `LIE`), ship synthesised
    squads. Fixtures are the 33-matchday triple round robin before the MD 33
    split (SSL) and the 36-matchday quadruple round robin (SCL).
    """
    rows = SWITZERLAND_SSL if competition_id == "SSL" else SWITZERLAND_SCL
    _seed_curated_rows(competition_id, snapshot, rows, "Switzerland")
    sheet = sheet_rows()
    on = str(spec_for(competition_id)["rules"]["season_start"])
    taken_players = {str(p["id"]) for c in snapshot.get("clubs", []) for p in c.get("players", [])
                     if PLAYER_ID_RE.match(str(p.get("id", "")))}
    high, low = spec_for(competition_id).get("strength", (74.0, 55.0))
    step = (float(high) - float(low)) / float(max(len(rows) - 1, 1))
    place = {str(row[0]): i for i, row in enumerate(rows)}
    for club in comp_clubs(snapshot, competition_id):
        sheet_club = SWITZERLAND_SHEET_CLUBS.get(str(club["name"]), "")
        if sheet_club == "":
            continue
        base = int(round(float(high) - step * place.get(str(club["name"]), len(rows) - 1)))
        players = _sheet_squad(sheet, sheet_club, base, str(club["id"]), SWITZERLAND_FOREIGN,
                               "Switzerland", on)
        for p in players:
            p["id"] = player_id_for("", str(club["name"]), str(p["name"]), taken_players)
            taken_players.add(str(p["id"]))
            p["club_base"] = float(base)
        club["players"] = players


def seed_israel(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed Ligat Ha'Al or Liga Leumit from curated rows.

    Both tiers ship curated identities from `tools/seed/israel_seed.py`; the EA
    FC 26 sheet carries no Israeli club, so every squad is synthesised. Fixtures
    are the 26-matchday double round robin before the MD 26 6/8 split (IPL) and
    the 30-matchday double round robin before the MD 30 8/8 split (IL2).
    """
    rows = ISRAEL_IPL if competition_id == "IPL" else ISRAEL_IL2
    _seed_curated_rows(competition_id, snapshot, rows, "Israel")


def seed_scotland(competition_id: str, snapshot: dict, season: int = 2026) -> None:
    """Seed SPFL League One or League Two from curated rows.

    ESPN publishes no usable 2026/27 `sco.3` / `sco.4` field for this window,
    so both tiers ship the curated identities from `tools/seed/scotland_seed.py`
    with synthesised squads, like the Belgian, Portuguese and Spanish lower
    tiers. Fixtures are the 36-matchday quadruple round robin.
    """
    rows = SCOTLAND_SL1 if competition_id == "SL1" else SCOTLAND_SL2
    names = {(str(abbr), str(name)) for name, abbr, *_rest in rows}
    snapshot["clubs"] = [
        c for c in snapshot.get("clubs", [])
        if not (int(c.get("stub", 0)) == 1
                and str(c.get("competition_id", "")) in ("SCUP", "SLC")
                and (str(c.get("abbr", "")), str(c.get("name", ""))) in names)
    ]
    _seed_curated_rows(competition_id, snapshot, rows, "Scotland")

def build_fixtures_offline(competition_id: str, by_group: dict[str, list[str]],
                           rules: dict) -> list[dict]:
    """A full double round robin per group, unplayed, dated like the calendar.

    The seed stores fixtures for a snapshot; these ship unplayed so a new save
    can be generated from real membership. The game rebuilds its own calendar,
    so this list only has to be complete and collision-free for `verify`.
    """
    start = str(rules.get("season_start", "2026-08-21"))
    end = str(rules.get("season_end", "2027-05-30"))
    fixtures: list[dict] = []
    for group, clubs in by_group.items():
        single = _round_robin(clubs)
        mirror = [[(away, home) for home, away in rnd] for rnd in single]
        target = int(rules.get("split_after", 0)) or int(rules.get("matchdays", 0))
        legs = 2
        if single and target > 2 * len(single) and target % len(single) == 0:
            legs = target // len(single)
        rounds = single + mirror
        remaining = legs - 2
        while remaining > 0:
            extra = _circulant_leg(clubs, single)
            rounds += extra
            remaining -= 1
            if remaining > 0:
                rounds += [[(b, a) for a, b in rnd] for rnd in extra]
                remaining -= 1
        dates = _round_dates(start, end, len(rounds), rules.get("winter_break") or {})
        letter = group.replace("Group ", "g").lower()
        for r, rnd in enumerate(rounds):
            date = dates[min(r, len(dates) - 1)]
            for k, (home, away) in enumerate(rnd):
                fixtures.append({
                    "id": f"{competition_id.lower()}-{letter}-{r + 1:02d}-{k}",
                    "competition_id": competition_id, "matchday": r + 1,
                    "kickoff": date, "home": home, "away": away,
                    "home_goals": 0, "away_goals": 0, "played": 0,
                })
    return fixtures


def _circulant_leg(clubs: list[str], single: list[list[tuple[str, str]]]) -> list[list[tuple[str, str]]]:
    """Re-orient a single round robin so each club hosts n/2 - 1 or n/2 ties."""
    index = {club: i for i, club in enumerate(clubs)}
    n = len(clubs)
    rounds: list[list[tuple[str, str]]] = []
    for rnd in single:
        pairs: list[tuple[str, str]] = []
        for a, b in rnd:
            gap = (index[b] - index[a]) % n
            a_hosts = gap < n / 2 or (gap == n / 2 and index[a] < n / 2)
            pairs.append((a, b) if a_hosts else (b, a))
        rounds.append(pairs)
    return rounds


def _round_robin(clubs: list[str]) -> list[list[tuple[str, str]]]:
    pool = list(clubs)
    if len(pool) % 2 == 1:
        pool.append("BYE")
    n = len(pool)
    rotation = list(pool)
    rounds: list[list[tuple[str, str]]] = []
    for r in range(n - 1):
        pairs: list[tuple[str, str]] = []
        for i in range(n // 2):
            a, b = rotation[i], rotation[n - 1 - i]
            if a == "BYE" or b == "BYE":
                continue
            pairs.append((a, b) if (r + i) % 2 == 0 else (b, a))
        rounds.append(pairs)
        rotation = [rotation[0]] + rotation[-1:] + rotation[1:-1]
    return rounds


def _round_dates(start: str, end: str, count: int, gap: dict | None = None) -> list[str]:
    from datetime import date, timedelta
    first = date.fromisoformat(start)
    last = date.fromisoformat(end)
    span = max((last - first).days, 1)
    if not gap:
        return [str(first + timedelta(days=round(span * i / max(count - 1, 1))))
                for i in range(count)]
    off = date.fromisoformat(str(gap["from"]))
    back = date.fromisoformat(str(gap["to"]))
    pause = (back - off).days + 1
    play = max(span - pause, 1)
    dates: list[str] = []
    for i in range(count):
        day = first + timedelta(days=round(play * i / max(count - 1, 1)))
        if day >= off:
            day += timedelta(days=pause)
        dates.append(str(day))
    return dates


STUB_ROLES = [
    ("GK", "GK"), ("RB", "RB"), ("RCB", "CB"), ("LCB", "CB"), ("LB", "LB"),
    ("RDM", "CDM"), ("LDM", "CDM"), ("RW", "RW"), ("CAM", "CAM"), ("LW", "LW"),
    ("ST", "ST"), ("GK", "GK"), ("RCB", "CB"), ("LB", "LB"), ("RDM", "CDM"),
    ("RW", "RW"), ("LW", "LW"), ("ST", "ST"),
]

STUB_COLORS = [
    "#1f4e79", "#7a1f1f", "#1d5c3a", "#5b3a86", "#8a5a00", "#0f5f6e",
    "#4a4a4a", "#7a2f5a", "#2f5d1f", "#63391f", "#1f3f7a", "#6e1f3f",
]


def _stub_club(cup_id: str, country: str, name: str, abbr: str, city: str,
               tier: int, region: str, band: int) -> dict:
    digest = hashlib.sha1(name.encode("utf-8")).hexdigest()
    h = int(digest[:8], 16)
    color = STUB_COLORS[h % len(STUB_COLORS)]
    ground = {"England": "Park", "Germany": "Stadion", "Spain": "Municipal",
              "Italy": "Stadio"}.get(country, "Stadium")
    style = {k: round(0.5 + _jitter(name + k, 12) / 100.0, 2) for k in STYLE_KEYS}
    return {
        "id": f"STUB-{name}",
        "name": name, "short": city, "abbr": abbr, "nickname": "", "manager": "",
        "stadium": f"{city} {ground}", "city": city,
        "capacity": 2500 + (h % 12) * 500, "formation": "4-4-2",
        "color": color, "color_dark": _shade(color, 0.62), "color_light": _shade(color, 1.35),
        "shorts": "#ffffff", "gk_color": "#1a1a1a", "text": _ink(color),
        "style": style,
        "players": _stub_squad(country, name, band),
        "competition_id": cup_id, "country": country,
        "stub": 1, "tier": tier, "region": region,
    }


def _stub_squad(country: str, club_name: str, band: int) -> list[dict]:
    player_country = "Türkiye" if country == "Turkey" else country
    players: list[dict] = []
    taken_names: set[str] = set()
    taken_full: set[str] = set()
    for i, (role, pos) in enumerate(STUB_ROLES):
        pair = seed_player_names.generate_pair(
            player_country, club_name, i, 0, taken_names, taken_full)
        player_name = pair["name"]
        full_name = pair["full_name"]
        taken_names.add(seed_player_names.normalise(player_name))
        taken_full.add(seed_player_names.normalise(full_name))
        base = band + (1.5 if i < 11 else -3.0)
        subs = fc_ratings.synthesize(base, role, _wobble(player_name + club_name))
        attrs = _card_from_subs(subs, role)
        players.append({
            "id": f"{club_name}-{i + 1}-{player_name}",
            "name": player_name, "full_name": full_name,
            "number": i + 1, "role": role, "pos": pos,
            "height": 172 + _jitter(club_name + player_name, 8),
            "squad": "starter" if i < 11 else "bench",
            "age": 19 + (int(hashlib.sha1(f"{club_name}{player_name}".encode()).hexdigest()[:4], 16) % 16),
            "nationality": player_country, "date_of_birth": "",
            "subs": subs, "club_base": float(base),
            "extras": {
                "potential": 0, "weak_foot": 0, "skill_moves": 0, "work_rate": "",
                "play_styles": "", "traits": "", "international_reputation": 1,
            },
            "ratings_matched": 0,
            **attrs,
        })
    return players


def _stub_rows() -> list[tuple[str, str, list]]:
    ## The Copa del Rey no longer needs its tier-3/4 stubs: real La Liga 2,
    ## Primera Federación and Segunda Federación clubs fill round 1 (see
    ## `_entry_members`). Only the fifth-tier preliminary stubs remain, so their
    ## count drops from 106 to 20 (DR-20261206-02, #1230).
    spanish = [row for row in SPANISH_STUBS if int(row[3]) >= 5]
    return [
        ("England", "FAC", ENGLISH_STUBS),
        ("Germany", "DFBP", GERMAN_STUBS),
        ("Spain", "CDR", spanish),
        ("Netherlands", "KNVB", DUTCH_STUBS),
        ("France", "CDF", FRENCH_STUBS),
        ("Portugal", "TDP", PORTUGUESE_STUBS),
        ("Belgium", "CC", BELGIAN_STUBS),
        ("Scotland", "SCUP", SCOTTISH_STUBS),
        ("Turkey", "TK", TURKISH_STUBS),
        ("Greece", "GFC", GREEK_STUBS),
        ("Czechia", "CZC", CZECH_STUBS),
        ("Norway", "NMC", NORWEGIAN_STUBS),
        ("Austria", "OFC", AUSTRIAN_STUBS),
        ("Poland", "PP", POLISH_STUBS),
        ("Australia", "AUC", AUSTRALIAN_STUBS),
        ("Japan", "EMPC", JAPANESE_STUBS),
        ("South Korea", "KORC", KOREAN_STUBS),
        ("Denmark", "DBP", DANISH_STUBS),
        ("Sweden", "SVC", SWEDISH_STUBS),
        ("Switzerland", "SC", SWISS_STUBS),
        ("Israel", "ISC", ISRAELI_STUBS),
    ]


def _club_index(snapshot: dict) -> dict[str, dict]:
    out: dict[str, dict] = {}
    for club in snapshot["clubs"]:
        name = str(club["name"])
        if name in out and str(out[name].get("competition_id", "")) != str(club.get("competition_id", "")):
            out[name] = club
            continue
        out.setdefault(name, club)
        out[name] = club
    return out


def _in_comp(by_comp: dict[str, list[dict]], competition_id: str, name: str) -> bool:
    for candidate in by_comp.get(competition_id, []):
        if str(candidate["name"]) == name:
            return True
    return False


def _entry_members(snapshot: dict) -> list[dict]:
    """The cup entry list: one row per (cup, club), role = the round it enters."""
    by_name = _club_index(snapshot)
    by_comp: dict[str, list[dict]] = {}
    for club in snapshot["clubs"]:
        by_comp.setdefault(str(club.get("competition_id", "")), []).append(club)
    members: list[dict] = []

    def add(cup_id: str, club: dict, role: str) -> None:
        members.append({"competition_id": cup_id, "member_id": str(club["id"]), "role": role})

    def club_of(competition_id: str, name: str) -> dict:
        for candidate in by_comp.get(competition_id, []):
            if str(candidate["name"]) == name:
                return candidate
        if name in by_name:
            return by_name[name]
        raise SystemExit(f"cup entrant {name} is not in the {competition_id} pool")

    for cid in ("L1", "L2", "NL"):
        for club_row in by_comp.get(cid, []):
            add("FAC", club_row, "R1")
    for cid in ("PL", "CH"):
        for club_row in by_comp.get(cid, []):
            add("FAC", club_row, "R3")
    for club_row in by_comp.get("FAC", []):
        add("FAC", club_row, "R1")

    table = {str(r["club_id"]): int(r["position"]) for r in snapshot.get("table", [])
             if str(r.get("competition_id", "")) == "L2"}
    for club_row in by_comp.get("L2", []):
        add("EFLC", club_row, "PR" if table.get(str(club_row["id"]), 99) >= 21 else "R1")
    for cid in ("L1", "CH"):
        for club_row in by_comp.get(cid, []):
            add("EFLC", club_row, "R1")
    for club_row in by_comp.get("PL", []):
        add("EFLC", club_row, "R3" if str(club_row["name"]) in PL_EUROPE else "R2")

    supercopa = set(PRIORS["SCE"]["entrants"])
    for club_row in by_comp.get("LL", []):
        add("CDR", club_row, "R32" if str(club_row["name"]) in supercopa else "R1")
    ## The Copa entry pool prefers real lower-tier clubs over stubs. Round 1
    ## holds 102 entrants: 16 La Liga clubs (all but the Supercopa four) plus 86
    ## lower-tier clubs. La Liga 2 and Primera Federación fill 62 of those 86,
    ## and the best-placed Segunda Federación clubs fill the rest, so the tier-3/4
    ## stubs drop out of the seed and only the fifth-tier preliminary stubs stay.
    lower_target = 86
    lower = list(by_comp.get("LL2", [])) + list(by_comp.get("LL3", []))
    remaining = max(lower_target - len(lower), 0)
    if remaining:
        ll4 = sorted(by_comp.get("LL4", []), key=lambda c: str(c.get("name", "")))
        lower.extend(ll4[:remaining])
    for club_row in lower:
        add("CDR", club_row, "R1")
    for club_row in by_comp.get("CDR", []):
        add("CDR", club_row, "PR" if int(club_row.get("tier", 4)) >= 5 else "R1")

    for cid in ("BL", "BL2"):
        for club_row in by_comp.get(cid, []):
            add("DFBP", club_row, "R1")
    for club_row in by_comp.get("DFBP", []):
        add("DFBP", club_row, "R1")

    ci_preliminary = set(CI_PRELIMINARY)
    ci_preliminary_c = set(CI_PRELIMINARY_C)
    ci_seeded = set(CI_SEEDS)
    for club_row in by_comp.get("SB", []):
        add("CI", club_row, "PR" if str(club_row["name"]) in ci_preliminary else "R1")
    for club_row in by_comp.get("SA", []):
        add("CI", club_row, "R16" if str(club_row["name"]) in ci_seeded else "R1")
    for club_row in by_comp.get("SC3", []):
        if str(club_row["name"]) in ci_preliminary_c:
            add("CI", club_row, "PR")
    for club_row in by_comp.get("CI", []):
        add("CI", club_row, "PR")

    for name in PRIORS["CS"]["entrants"]:
        add("CS", club_of("PL", name), "F")
    for name in PRIORS["DFLS"]["entrants"]:
        add("DFLS", club_of("BL", name), "F")
    for name in PRIORS["SCE"]["entrants"]:
        add("SCE", club_of("LL", name), "SF")
    for name in PRIORS["SCI"]["entrants"]:
        add("SCI", club_of("SA", name), "F")

    for cid in ("ER", "ED"):
        for club_row in by_comp.get(cid, []):
            add("KNVB", club_row, "R1")
    for club_row in by_comp.get("KNVB", []):
        add("KNVB", club_row, "R1")
    for name in PRIORS["JCS"]["entrants"]:
        add("JCS", club_of("ER", name), "F")

    for club_row in by_comp.get("FL2", []):
        add("CDF", club_row, "R8")
    for club_row in by_comp.get("CDF", []):
        add("CDF", club_row, "R8")
    for club_row in by_comp.get("FL", []):
        add("CDF", club_row, "R64")
    for name in PRIORS["TDC"]["entrants"]:
        add("TDC", club_of("FL", name), "F")

    ## Taca de Portugal: the 24 lower-tier stubs enter round one, the 16 Liga
    ## Portugal 2 non-reserve clubs join round two and the 18 Liga Portugal 1
    ## clubs enter round three.
    for club_row in by_comp.get("TDP", []):
        add("TDP", club_row, "R1")
    for club_row in by_comp.get("LP2", []):
        if str(club_row.get("reserve_of", "")) != "":
            continue
        add("TDP", club_row, "R2")
    for club_row in by_comp.get("LP1", []):
        add("TDP", club_row, "R3")

    ## Taca da Liga: the prior-season eight, seeded by place. The seed freezes
    ## season one's field; a rollover rebuilds it from the archive.
    for name in PRIORS["TDL"]["entrants"]:
        add("TDL", club_of("LP1", name) if _in_comp(by_comp, "LP1", name)
            else club_of("LP2", name), "QF")

    for name in PRIORS["SCO"]["entrants"]:
        add("SCO", club_of("LP1", name), "F")

    ## Croky Cup: the 18 lower-tier stubs plus the 12 non-reserve Challenger Pro
    ## League clubs and the two Pro League clubs the prior sends early enter
    ## round one; the other 16 Pro League clubs enter round two. The U23 sides
    ## are excluded by real law, so no reserve side takes a cup place.
    for club_row in by_comp.get("CC", []):
        add("CC", club_row, "R1")
    for club_row in by_comp.get("CPL", []):
        if str(club_row.get("reserve_of", "")) != "":
            continue
        add("CC", club_row, "R1")
    for name in PRIORS["CC"]["early"]:
        add("CC", club_of("JP", name), "R1")
    for club_row in by_comp.get("JP", []):
        if str(club_row["name"]) in PRIORS["CC"]["early"]:
            continue
        add("CC", club_row, "R2")
    for name in PRIORS["BSC"]["entrants"]:
        add("BSC", club_of("JP", name), "F")

    ## Scottish Cup: the ten tier-5 Highland / Lowland stubs, the 10
    ## Championship, 10 League One and 10 League Two clubs enter round one
    ## (20 ties); the 12 Premiership clubs join at the round of 32.
    for club_row in by_comp.get("SCUP", []):
        add("SCUP", club_row, "R1")
    for cid in ("SCH", "SL1", "SL2"):
        for club_row in by_comp.get(cid, []):
            add("SCUP", club_row, "R1")
    for club_row in by_comp.get("SPL", []):
        add("SCUP", club_row, "R32")

    ## Scottish League Cup: the first five League One clubs by name, the 10
    ## Championship clubs and the seven non-UEFA Premiership clubs enter round
    ## one; the five UEFA-qualified Premiership clubs wait for the round of 16.
    ## The five byes are the season's real Scottish continental entrants,
    ## topped up by table place if that field is short.
    slc_sl1 = sorted(by_comp.get("SL1", []), key=lambda c: str(c.get("name", "")))[:5]
    for club_row in slc_sl1:
        add("SLC", club_row, "R1")
    for club_row in by_comp.get("SCH", []):
        add("SLC", club_row, "R1")
    slc_byes: list[str] = []
    for rounds in UEFA_ENTRANTS.values():
        for pool in rounds.values():
            for entrant_iso, name in pool:
                if entrant_iso != "SCO" or name in slc_byes:
                    continue
                if _in_comp(by_comp, "SPL", name):
                    slc_byes.append(name)
    if len(slc_byes) < 5:
        table = {str(r["club_id"]): int(r["position"]) for r in snapshot.get("table", [])
                 if str(r.get("competition_id", "")) == "SPL"}
        pool = sorted(by_comp.get("SPL", []),
                      key=lambda c: table.get(str(c["id"]), 99))
        for club_row in pool:
            if len(slc_byes) >= 5:
                break
            if str(club_row["name"]) not in slc_byes:
                slc_byes.append(str(club_row["name"]))
    for club_row in by_comp.get("SPL", []):
        add("SLC", club_row, "R16" if str(club_row["name"]) in slc_byes else "R1")

    ## Turkiye Kupasi: the 16 lower-tier stubs enter round one, the 20 1. Lig
    ## clubs join round two and the 18 Super Lig clubs enter at the round of 32.
    for club_row in by_comp.get("TK", []):
        add("TK", club_row, "R1")
    for club_row in by_comp.get("TL1", []):
        add("TK", club_row, "R2")
    for club_row in by_comp.get("TSL", []):
        add("TK", club_row, "R32")
    for name in PRIORS["TSK"]["entrants"]:
        add("TSK", club_of("TSL", name), "SF")

    ## Greek Football Cup: the 23 lower-tier stubs and the 13 eligible Super
    ## League 2 clubs (B-teams excluded) enter round one; the 14 Super League 1
    ## clubs join at the round of 32.
    for club_row in by_comp.get("GFC", []):
        add("GFC", club_row, "R1")
    for club_row in by_comp.get("GSL2", []):
        if str(club_row.get("reserve_of", "")) != "":
            continue
        add("GFC", club_row, "R1")
    for club_row in by_comp.get("GSL", []):
        add("GFC", club_row, "R32")
    for name in PRIORS["GSC"]["entrants"]:
        add("GSC", club_of("GSL", name), "F")
    ## MOL Cup: the 18 lower-tier stubs and the 14 eligible Chance Národní Liga
    ## clubs (B-teams excluded) enter round one (16 ties); the 16 Chance Liga
    ## clubs join at the round of 32. No Czech Super Cup (discontinued in 2015).
    for club_row in by_comp.get("CZC", []):
        add("CZC", club_row, "R1")
    for club_row in by_comp.get("CZ2", []):
        if str(club_row.get("reserve_of", "")) != "":
            continue
        add("CZC", club_row, "R1")
    for club_row in by_comp.get("CZ1", []):
        add("CZC", club_row, "R32")
    ## NM Cupen: all 64 clubs enter round one (32 ties) -- the 16 Eliteserien
    ## clubs, the 16 OBOS-ligaen clubs and the 32 PostNord-ligaen stubs. No
    ## Norwegian Super Cup (Mesterfinalen has been inactive since 2018).
    for cid in ("ELS", "OBO", "NMC"):
        for club_row in by_comp.get(cid, []):
            add("NMC", club_row, "R1")
    ## ÖFB-Cup: all 64 clubs enter round one (32 ties) — the 40 Regionalliga
    ## stubs, the 12 eligible 2. Liga clubs (the four B-teams excluded) and the
    ## 12 Bundesliga clubs. No Austrian Supercup (discontinued in 2004).
    for club_row in by_comp.get("OFC", []):
        add("OFC", club_row, "R1")
    for club_row in by_comp.get("AL2", []):
        if str(club_row.get("reserve_of", "")) != "":
            continue
        add("OFC", club_row, "R1")
    for club_row in by_comp.get("ABL", []):
        add("OFC", club_row, "R1")
    ## Puchar Polski (#1902): 64 clubs all in R1 -- 28 II/III liga stubs, 18 I
    ## liga clubs and 18 Ekstraklasa clubs. Superpuchar Polski pairs the prior
    ## EKS champion (Lech Poznań) with the PP winner (Jagiellonia Białystok).
    for club_row in by_comp.get("PP", []):
        add("PP", club_row, "R1")
    for club_row in by_comp.get("PL1", []):
        add("PP", club_row, "R1")
    for club_row in by_comp.get("EKS", []):
        add("PP", club_row, "R1")
    for name in PRIORS["SPP"]["entrants"]:
        add("SPP", club_of("EKS", name), "F")
    ## Australia Cup (DR-20261222-03): 32 clubs all in the Round of 32 -- the 22
    ## member-federation stubs and the ten Australian A-League Men clubs. The two
    ## New Zealand clubs are not eligible. No Australian Super Cup.
    for club_row in by_comp.get("AUC", []):
        add("AUC", club_row, "R32")
    for club_row in by_comp.get("ALM", []):
        if str(club_row["name"]) not in NEW_ZEALAND:
            add("AUC", club_row, "R32")
    ## Emperor's Cup (DR-20261222-07): 64 clubs, all in round one -- the 24 J3
    ## and prefectural stubs and the 40 J1 and J2 clubs.
    for club_row in by_comp.get("EMPC", []):
        add("EMPC", club_row, "R1")
    for cid in ("J1L", "J2L"):
        for club_row in by_comp.get(cid, []):
            add("EMPC", club_row, "R1")
    ## Levain Cup: 60 clubs -- the 20 J3 stubs, the J2 and the J1 clubs in the
    ## first round; the prior season's J1 top four take byes into the second.
    for club_row in by_comp.get("EMPC", []):
        if int(club_row.get("tier", 0)) == 3:
            add("LEVC", club_row, "R1")
    for club_row in by_comp.get("J2L", []):
        add("LEVC", club_row, "R1")
    for club_row in by_comp.get("J1L", []):
        add("LEVC", club_row, "R2" if str(club_row["name"]) in LEVC_BYES else "R1")
    ## Korea Cup (DR-20261222-08): 32 clubs all in the round of 32 -- the six
    ## K3/K4 stubs, the 14 K League 2 clubs and the 12 K League 1 clubs.
    for cid in ("KORC", "KL2", "KL1"):
        for club_row in by_comp.get(cid, []):
            add("KORC", club_row, "R32")
    ## DBU Pokalen (DR-20261223-01): 58 clubs -- the 34 lower-league stubs, the
    ## 12 Betinia Liga clubs and the bottom six Superliga clubs in round one
    ## (52), the top six Superliga clubs in round two (6).
    for club_row in by_comp.get("DBP", []):
        add("DBP", club_row, "R1")
    for club_row in by_comp.get("DSL2", []):
        add("DBP", club_row, "R1")
    for club_row in by_comp.get("DSL", []):
        add("DBP", club_row, "R2" if str(club_row["name"]) in DBU_R2 else "R1")
    ## Svenska Cupen (#2364): all 64 Swedish clubs enter round one --
    ## the 16 Allsvenskan clubs, the 16 Superettan clubs and the 32 Ettan stubs.
    for cid in ("ASV", "SUP", "SVC"):
        for club_row in by_comp.get(cid, []):
            add("SVC", club_row, "R1")

    ## Swiss Cup (#2555): the 12 SSL clubs, the nine non-LIE SCL clubs and the
    ## 43 SUI-* stubs enter round one; FC Vaduz (association LIE) is excluded.
    for cid in ("SSL", "SCL"):
        for club_row in by_comp.get(cid, []):
            country = str(club_row.get("country", ""))
            if country in ("LIE", "Liechtenstein"):
                continue
            add("SC", club_row, "R1")
    for club_row in by_comp.get("SC", []):
        add("SC", club_row, "R1")

    ## Israel State Cup (DR-20261226-01): the 14 IPL clubs, 16 IL2 clubs and the
    ## 34 lower-tier ISR-* stubs enter round one. The Super Cup pairs the prior
    ## IPL champion (Hapoel Be'er Sheva) with the State Cup winner (Maccabi Tel Aviv).
    for cid in ("IPL", "IL2", "ISC"):
        for club_row in by_comp.get(cid, []):
            add("ISC", club_row, "R1")
    for name in PRIORS["ISSC"]["entrants"]:
        add("ISSC", club_of("IPL", name), "F")
    return members


def seed_cups(snapshot: dict) -> dict:
    """Add the cup catalogue, its stubs, entry membership and priors."""
    for cid, spec in CUPS.items():
        row = {
            "id": cid, "name": spec["name"], "short_name": spec["short_name"],
            "country": spec["country"], "espn": "",
            "rules": dict(spec["rules"], kind=spec["kind"]),
        }
        existing = next((c for c in snapshot["competitions"] if str(c["id"]) == cid), None)
        if existing is None:
            snapshot["competitions"].append(row)
        else:
            existing.update(row)

    for club in snapshot["clubs"]:
        if int(club.get("stub", 0)):
            continue
        cid = str(club.get("competition_id", ""))
        city = str(club.get("city", ""))
        if cid in ("PL", "CH", "L1", "L2", "NL"):
            club["region"] = "north" if city in NORTH_CITIES else "south"
            if str(club.get("name", "")) == "Barnsley":
                club["region"] = "north"
        elif cid in ("LL", "LL2"):
            club["region"] = "north" if city in SPANISH_NORTH else "south"
        elif cid in ("ER", "ED"):
            club["region"] = "north" if city in DUTCH_NORTH_CITIES else "south"
        elif cid in ("FL", "FL2"):
            club["region"] = "north" if city in FRENCH_NORTH_CITIES else "south"

    ## Drop only the cup catalogue's own stale stubs: a stub owned by another
    ## seed command (the UEFA entry lists) is not the cups' business.
    wanted = {row[0] for _, _, rows in _stub_rows() for row in rows}
    snapshot["clubs"] = [
        c for c in snapshot["clubs"]
        if not (int(c.get("stub", 0)) == 1
                and str(c.get("competition_id", "")) in CUPS
                and str(c["name"]) not in wanted)
    ]
    present = {str(c["name"]) for c in snapshot["clubs"]}
    for country, cup_id, rows in _stub_rows():
        for name, abbr, city, tier, region, band in rows:
            if name in present:
                continue
            club = _stub_club(cup_id, country, name, abbr, city, tier, region, band)
            if not str(club.get("preferred_formation", "")):
                club["preferred_formation"] = DEFAULT_FORMATION
                club["second_formation"] = ""
                club["formation_source"] = "stub"
                club["formation_profile"] = {}
            snapshot["clubs"].append(club)
            present.add(name)

    ## The domestic pools are rebuilt from scratch; every other membership
    ## (the UEFA entry lists) belongs to its own seed command and is kept.
    kept = [m for m in snapshot.get("members", [])
            if str(m.get("competition_id", "")) not in CUPS]
    snapshot["members"] = kept + _entry_members(snapshot)
    snapshot["season_label"] = snapshot.get("season_label", "2026-27")
    return snapshot


def _pin_supercopa(snapshot: dict) -> None:
    by_name = _club_index(snapshot)
    for comp in snapshot["competitions"]:
        cid = str(comp["id"])
        prior = PRIORS.get(cid, {}).get("semi_finals")
        if not prior:
            continue
        pairs = [[str(by_name[name]["id"]) for name in pair] for pair in prior]
        comp["rules"]["semi_finals"] = pairs


def cmd_seed_cups(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    snapshot = upgrade(snapshot)
    seed_cups(snapshot)
    snapshot = remap_ids(snapshot)
    _pin_supercopa(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    for cid in CUPS:
        roles: dict[str, int] = {}
        for row in snapshot["members"]:
            if row["competition_id"] == cid:
                roles[row["role"]] = roles.get(row["role"], 0) + 1
        print(f"{cid}: {sum(roles.values())} entrants {roles}")
    return 0


def reserve_clubs(snapshot: dict) -> list[dict]:
    """Mint each association's authored reserve stubs deterministically.

    A reserve stub is a real club row (identity, colours, an eleven-player squad)
    that carries no competition membership until a gained place pulls it. It is
    generated here rather than stored in the snapshot so the readable source
    stays small; the ids are UUIDs from the same namespace, so a rebuild mints
    the same club and players every time (never minted at runtime, `C-UEFA-08`).
    """
    import uefa_coefficients

    taken_clubs = {str(c["id"]) for c in snapshot["clubs"]}
    taken_players = {str(p["id"]) for c in snapshot["clubs"] for p in c["players"]}
    out: list[dict] = []
    for iso, stubs in uefa_coefficients.reserve().items():
        entrant = _uefa_entrant_competition(iso)
        for label, abbr, city, band in stubs:
            club = _uefa_stub_club(entrant, iso, label, abbr, city, band)
            club["players"] = club["players"][:15]
            club["id"] = club_id_for(entrant, abbr, taken_clubs, iso)
            taken_clubs.add(str(club["id"]))
            club["reserve_stub"] = 1
            club["preferred_formation"] = DEFAULT_FORMATION
            club["formation_source"] = "stub"
            for player in club["players"]:
                minted = player_id_for("", label, str(player["name"]), taken_players)
                player["id"] = minted
                taken_players.add(minted)
            out.append(club)
    return out


def _zoned(competition_id: str) -> bool:
    """A competition whose field is split into two zones (the Argentine pair)."""
    spec = COMPETITIONS.get(competition_id, {})
    return int(spec.get("rules", {}).get("zones", 0)) > 1


def seed_fixture_count(competition_id: str, size: int) -> int:
    """The fixtures a league's readable seed must carry.

    Most tiers play a double round robin. The Championship plays a quadruple
    round robin (each pair twice home and twice away), and the split
    Premiership seed carries only its 198 pre-split fixtures: the five split
    rounds are generated at runtime from the locked MD 33 table. A Greek
    Super League 1 seed carries the 182 double round-robin fixtures of the
    regular season; its 3-way post-split rounds land at runtime from the
    locked MD 26 table (`split_bands`). A Czech Chance Liga seed carries the
    240 double round-robin fixtures of the regular season; its 3-band
    post-split rounds land at runtime from the locked MD 30 table
    (`split_bands`). An Austrian Bundesliga seed carries the 132 double
    round-robin fixtures of the regular season; its 6/6 post-split rounds land
    at runtime from the locked MD 22 table (`split_bands`).
    """
    rules = COMPETITIONS.get(competition_id, {}).get("rules", {})
    if int(rules.get("split_after", 0)) > 0:
        if rules.get("split_bands"):
            return size * (size - 1)
        return size * (size - 1) * 3 // 2
    if competition_id in ("SCH",):
        return size * (size - 1) * 2
    matchdays = int(rules.get("matchdays", 0))
    if matchdays > 2 * (size - 1):
        return size * matchdays // 2
    return size * (size - 1)


def fill_lower_formations(snapshot: dict, competition_id: str) -> int:
    """Give a freshly seeded non-top-flight club its authored lower-tier shape."""
    filled = 0
    for club in comp_clubs(snapshot, competition_id):
        if str(club.get("preferred_formation", "")):
            continue
        system = lower_league_system(str(club["id"]))
        club["preferred_formation"] = system["preferred_formation"]
        club["second_formation"] = system["second_formation"]
        club["formation_source"] = system["formation_source"]
        club["formation_profile"] = system["formation_profile"]
        filled += 1
    return filled


def _insert_conmebol_extras(con: sqlite3.Connection, snapshot: dict) -> None:
    """Ship the frozen 2026 CONMEBOL ranking, the zoned leagues' zones and the
    Argentine Promedio priors."""
    by_id = {str(c["id"]): c for c in snapshot["clubs"]}
    ranking = snapshot.get("conmebol_ranking", {})
    rows = [(club_id, str(by_id[club_id].get("country", "")), float(score))
            for club_id, score in ranking.items() if club_id in by_id]
    con.executemany(
        "INSERT OR REPLACE INTO conmebol_club_ranking VALUES (?,?,?)", rows)
    zones = [(str(c["id"]), str(c.get("competition_id", "")), str(c.get("zone", "")))
             for c in snapshot["clubs"] if str(c.get("zone", "")) != ""]
    con.executemany("INSERT OR REPLACE INTO club_zone VALUES (?,?,?)", zones)
    con.executemany("INSERT OR REPLACE INTO promedio_prior VALUES (?,?,?)",
                    _promedio_priors(snapshot))


def _promedio_priors(snapshot: dict) -> list[tuple[str, int, int]]:
    """Frozen 2024+2025 Primera División points and matches per APD club.

    The 3-year Promedio needs two prior seasons. This seeds deterministic,
    balanced priors around the club's current table place so season one's
    Promedio table orders sensibly without inventing licensed history: a
    higher 2026 place carries a stronger 2024-25 total. A club gets 60 matches
    (30 per season) and a points total that steps down with its place.
    """
    import hashlib

    apd = [c for c in snapshot["clubs"] if str(c.get("competition_id", "")) == "APD"]
    apd.sort(key=lambda c: str(c["name"]))
    out: list[tuple[str, int, int]] = []
    size = max(len(apd), 1)
    for i, club in enumerate(apd):
        digest = hashlib.sha1(str(club["id"]).encode()).hexdigest()
        wobble = int(digest[:2], 16) % 7 - 3
        base = round(52.0 - float(i) * (22.0 / float(max(size - 1, 1))))
        points = max(20, int(round(base)) + wobble)
        out.append((str(club["id"]), points, 60))
    return out


def _insert_uefa_ranking(con: sqlite3.Connection, snapshot: dict) -> None:
    """Ship the access-by-rank table, the priors and the end-of-prior ranking."""
    priors = UEFA_prior_rows(snapshot)
    con.executemany(
        "INSERT OR REPLACE INTO uefa_access_rank "
        "VALUES (?,?,?,?,?,?)", priors["access"])
    con.executemany(
        "INSERT OR REPLACE INTO uefa_club_prior VALUES (?,?,?)", priors["club"])
    con.executemany(
        "INSERT OR REPLACE INTO uefa_association_prior VALUES (?,?,?,?,?)",
        priors["association"])
    con.executemany(
        "INSERT OR REPLACE INTO uefa_rank_prior VALUES (?,?)", priors["rank"])


def UEFA_prior_rows(snapshot: dict) -> dict:
    """Resolve the derived ranking tables against the shipped club ids."""
    import uefa_coefficients

    by_name = {str(club.get("name", "")): str(club["id"]) for club in snapshot["clubs"]}
    access: list[tuple] = []
    for rank, cid, rid, index, kind, detail in uefa_coefficients.access_rows():
        access.append((rank, cid, rid, index, kind, detail))
    club: list[tuple] = []
    for name, seasons in uefa_coefficients.club_priors().items():
        club_id = by_name.get(UEFA_ALIASES.get(name, name)) or by_name.get(name)
        if club_id is None:
            continue
        for season, coefficient in seasons.items():
            club.append((club_id, int(season), round(float(coefficient), 3)))
    association: list[tuple] = []
    for iso, seasons in uefa_coefficients.association_priors().items():
        for season, row in seasons.items():
            association.append((iso, int(season), round(float(row["coefficient"]), 3),
                                int(row["clubs"]), round(float(row["points"]), 3)))
    ranks: list[tuple] = []
    five_year = uefa_coefficients.association_five_year(
        uefa_coefficients.association_priors())
    ordered = sorted(five_year, key=lambda iso: (-five_year[iso], iso))
    for position, iso in enumerate(ordered):
        ranks.append((iso, position + 1))
    return {"access": access, "club": club, "association": association, "rank": ranks}


def uefa_prior_problems(snapshot: dict, con: sqlite3.Connection) -> list[str]:
    """Prove the shipped UEFA priors match the derived rows and the club-prior shape."""
    import uefa_coefficients

    problems = [f"uefa priors: {problem}" for problem in uefa_coefficients.verify_problems()]
    expected = UEFA_prior_rows(snapshot)
    tables = {
        "access": ("uefa_access_rank",
                   ("rank", "competition_id", "round_id", "slot_index", "slot_kind",
                    "slot_detail")),
        "club": ("uefa_club_prior", ("club_id", "season_index", "coefficient")),
        "association": ("uefa_association_prior",
                        ("association", "season_index", "coefficient", "clubs", "points")),
        "rank": ("uefa_rank_prior", ("association", "rank")),
    }
    for key, (table, columns) in tables.items():
        found = {tuple(row) for row in con.execute(
            "SELECT %s FROM %s;" % (", ".join(columns), table)).fetchall()}
        wanted = {tuple(row) for row in expected[key]}
        if found != wanted:
            problems.append(
                f"uefa priors: {table} differs from the derived rows "
                f"({len(wanted - found)} missing, {len(found - wanted)} extra)")
    return problems


def _uefa_stub_club(competition_id: str, iso: str, name: str, abbr: str, city: str,
                    band: int) -> dict:
    """A continental entrant's identity: no licensed squad, a playable band."""
    club = _stub_club(competition_id, iso, name, abbr, city, 1, "", band)
    club["id"] = f"STUB-{name}"
    club["competition_id"] = competition_id
    club["country"] = iso
    club["stadium"] = f"{city} Stadium"
    club["capacity"] = 8000 + (int(hashlib.sha1(name.encode()).hexdigest()[:4], 16) % 24) * 1000
    club["preferred_formation"] = DEFAULT_FORMATION
    club["second_formation"] = ""
    club["formation_source"] = "stub"
    club["formation_profile"] = {}
    for player in club["players"]:
        player["nationality"] = iso
    return club


def _uefa_members(snapshot: dict) -> list[dict]:
    """One row per (competition, club) with role = the round the club enters."""
    by_name: dict[str, dict] = {}
    by_name_iso: dict[tuple[str, str], dict] = {}
    for club in snapshot["clubs"]:
        name = str(club.get("name", ""))
        by_name.setdefault(name, club)
        by_name_iso.setdefault((name, str(club.get("country", ""))), club)
    members: list[dict] = []
    problems: list[str] = []
    for cid, rounds in UEFA_ENTRANTS.items():
        for round_id, entrants in rounds.items():
            for iso, name in entrants:
                key = UEFA_ALIASES.get(name, name)
                club = by_name_iso.get((key, iso)) or by_name.get(key)
                if club is None:
                    problems.append(f"{cid} {round_id}: {iso} {name} has no club")
                    continue
                members.append({"competition_id": cid, "member_id": str(club["id"]),
                                "role": round_id})
    if problems:
        raise SystemExit("UEFA entrants unresolved:\n  " + "\n  ".join(problems[:20]))
    return members


def _uefa_access_rules(snapshot: dict) -> None:
    """Check the shipped entry list against the frozen 2026/27 access list.

    The frozen `shape`, `access` and `pot_bands` rules are superseded by the
    live access-by-rank table and coefficient ledger (#1016); the check stays so
    a seed refresh still proves its member counts match the published list.
    """
    by_id = {str(club["id"]): club for club in snapshot["clubs"]}
    for cid in UEFA_COMPETITIONS:
        shape: dict[str, dict[str, int]] = {}
        for row in snapshot["members"]:
            if str(row["competition_id"]) != cid:
                continue
            club = by_id.get(str(row["member_id"]), {})
            iso = str(club.get("country", ""))
            if iso == "":
                continue
            counted = shape.setdefault(iso, {})
            role = str(row.get("role", ""))
            counted[role] = counted.get(role, 0) + 1
        for iso, access in UEFA_ACCESS.items():
            for round_id, slots in access.get(cid, {}).items():
                got = int(shape.get(iso, {}).get(round_id, 0))
                if got != len(slots):
                    raise SystemExit(
                        f"{cid} {iso} {round_id}: the entry list holds {got} places, "
                        f"the access list names {len(slots)}")


def seed_uefa(snapshot: dict) -> dict:
    """Add the three continental competitions, their stubs and entry membership."""
    for cid, spec in UEFA_COMPETITIONS.items():
        row = {
            "id": cid, "name": spec["name"], "short_name": spec["short_name"],
            "country": spec["country"], "espn": "",
            "rules": dict(spec["rules"], kind=spec["kind"]),
        }
        existing = next((c for c in snapshot["competitions"] if str(c["id"]) == cid), None)
        if existing is None:
            snapshot["competitions"].append(row)
        else:
            existing.update(row)
    wanted = {name: (abbr, city, band, iso) for name, abbr, city, band, iso in UEFA_STUBS}
    entry_of: dict[str, str] = {}
    for cid, rounds in UEFA_ENTRANTS.items():
        for entrants in rounds.values():
            for _, name in entrants:
                entry_of.setdefault(name, cid)
    ## An association with a domestic league ships real clubs, never stubs. Any
    ## stale stub for such an association (an earlier seed's NED-* rows) is
    ## dropped here, so the entrant list resolves to the pyramid's own clubs.
    ## A stub whose alias names a real seeded club (FC Vaduz for Vaduz) retires
    ## the same way, so a cross-border club keeps one record.
    domestic = {iso for iso in UEFA_ASSOCIATION_LEAGUE}
    real_pairs = {(str(c.get("name", "")), str(c.get("country", "")))
                  for c in snapshot["clubs"] if int(c.get("stub", 0)) == 0}
    snapshot["clubs"] = [
        c for c in snapshot["clubs"]
        if not (int(c.get("stub", 0)) == 1
                and str(c.get("competition_id", "")) in UEFA_COMPETITIONS
                and (str(c.get("country", "")) in domestic
                     or (UEFA_ALIASES.get(str(c.get("name", "")),
                                          str(c.get("name", ""))),
                         str(c.get("country", ""))) in real_pairs))
    ]
    by_name = {str(c.get("name", "")): c for c in snapshot["clubs"]}
    for name, (abbr, city, band, iso) in wanted.items():
        existing = by_name.get(UEFA_ALIASES.get(name, name)) or by_name.get(name)
        if existing is not None and int(existing.get("stub", 0)) == 0:
            if str(existing.get("country", "")) == iso:
                continue
            existing = None
        if iso in domestic:
            continue
        cid = entry_of.get(name, "UCL")
        club = _uefa_stub_club(cid, iso, name, abbr, city, band)
        if existing is not None:
            snapshot["clubs"].remove(existing)
        snapshot["clubs"].append(club)
        by_name[name] = club
    kept = [m for m in snapshot.get("members", [])
            if str(m.get("competition_id", "")) not in UEFA_COMPETITIONS]
    snapshot["members"] = kept + _uefa_members(snapshot)
    _seed_uefa_reserve(snapshot)
    return snapshot


def _seed_uefa_reserve(snapshot: dict) -> None:
    """Author each association's reserve stubs so a gained place never mints a club.

    A reserve stub is an ordinary club record below the association's current
    entrants; it carries no competition_member row until a place is gained.
    """
    import uefa_coefficients

    by_name = {str(c.get("name", "")): c for c in snapshot["clubs"]}
    for iso, stubs in uefa_coefficients.reserve().items():
        entrant = _uefa_entrant_competition(iso)
        for label, abbr, city, band in stubs:
            if label in by_name:
                continue
            club = _uefa_stub_club(entrant, iso, label, abbr, city, band)
            club["reserve_stub"] = 1
            club["preferred_formation"] = DEFAULT_FORMATION
            club["formation_source"] = "stub"
            snapshot["clubs"].append(club)
            by_name[label] = club


def _uefa_entrant_competition(iso: str) -> str:
    for cid, rounds in UEFA_ENTRANTS.items():
        for entrants in rounds.values():
            for entrant_iso, _name in entrants:
                if entrant_iso == iso:
                    return cid
    return "UECL"


def seed_conmebol(snapshot: dict) -> dict:
    """Add the three CONMEBOL competitions, the 36 stubs and season-one fields.

    Brazil, Argentina, Colombia, Uruguay, Ecuador and Chile enter from real
    seeded clubs (their frozen 2026 order); the other four associations enter
    authored stubs. A stub is minted
    once here and never at runtime (`C-CONM-06`).
    """
    for cid, spec in CONMEBOL_COMPETITIONS.items():
        row = {
            "id": cid, "name": spec["name"], "short_name": spec["short_name"],
            "country": spec["country"], "espn": "",
            "rules": dict(spec["rules"], kind=spec["kind"],
                          confederation=spec["confederation"]),
        }
        existing = next((c for c in snapshot["competitions"] if str(c["id"]) == cid), None)
        if existing is None:
            snapshot["competitions"].append(row)
        else:
            existing.update(row)
    _ensure_conmebol_stubs(snapshot)
    kept = [m for m in snapshot.get("members", [])
            if str(m.get("competition_id", "")) not in CONMEBOL_COMPETITIONS]
    snapshot["members"] = kept + _conmebol_members(snapshot)
    _seed_conmebol_ranking(snapshot)
    return snapshot


def _ensure_conmebol_stubs(snapshot: dict) -> None:
    """Mint the 36 authored CONMEBOL stubs (9 per non-playable association)."""
    _drop_conmebol_stubs(snapshot, set(CONMEBOL_ASSOCIATION_LEAGUE))
    by_name = {str(c.get("name", "")): c for c in snapshot["clubs"]}
    for name, abbr, city, band, iso, slot in conmebol_stubs():
        existing = by_name.get(name)
        if existing is not None and int(existing.get("stub", 0)) == 0:
            continue
        club = _uefa_stub_club(slot if slot != "RES" else "LIB", iso, name, abbr, city, band)
        club["region"] = iso
        club["conmebol_slot"] = slot
        if slot == "RES":
            club["reserve_stub"] = 1
        if existing is not None:
            snapshot["clubs"].remove(existing)
        snapshot["clubs"].append(club)
        by_name[name] = club


def _conmebol_members(snapshot: dict) -> list[dict]:
    """The season-one fields as `competition_member` rows (role = entry round).

    The field is `conmebol_entrants()`: the frozen 2026 domestic places, already
    partitioned so no club holds two entries. On top of them sit the two
    title-holder berths (§C-CONM-01): the 2025 Libertadores and Sudamericana
    champions each grant their association an extra Libertadores group-stage
    berth. When the champion already holds a domestic place, the extra berth
    cascades down that association's frozen order, so the field stays 47 distinct
    clubs and no club is double-entered.
    """
    by_name = {str(c["name"]): c for c in snapshot["clubs"]}
    members: list[dict] = []
    used: set[str] = set()
    field = conmebol_entrants()
    for cid, rounds in field.items():
        for round_id, pool in rounds.items():
            for iso, name in pool:
                club = _conmebol_club(by_name, iso, name)
                used.add(str(club["id"]))
                members.append({"competition_id": cid, "member_id": str(club["id"]),
                                "role": round_id})
    champions = [("BRA", "Flamengo"), ("ARG", "Racing Club")]
    for iso, _name in champions:
        club = _conmebol_berth_club(by_name, iso, used)
        used.add(str(club["id"]))
        members.append({"competition_id": "LIB", "member_id": str(club["id"]),
                        "role": "GS"})
    for iso, name in champions:
        club = _conmebol_club(by_name, iso, name)
        members.append({"competition_id": "REC", "member_id": str(club["id"]), "role": "F"})
    return members


def _conmebol_club(by_name: dict[str, dict], iso: str, name: str) -> dict:
    club = by_name.get(name)
    if club is None or str(club.get("country", "")) != iso:
        raise SystemExit(f"CONMEBOL entrant {name} ({iso}) is not in the seed")
    return club


def _conmebol_berth_club(by_name: dict[str, dict], iso: str, used: set[str]) -> dict:
    """The next club in an association's frozen order that holds no entry yet."""
    for name in CONMEBOL_RANKING.get(iso, []):
        club = by_name.get(name)
        if club is None or str(club.get("country", "")) != iso:
            continue
        if str(club["id"]) not in used:
            return club
    raise SystemExit(f"no free {iso} club for a title-holder berth")


def _seed_conmebol_ranking(snapshot: dict) -> None:
    """Freeze the 2026 CONMEBOL club ranking onto the snapshot.

    The ranking is a seeding score, high first. It is stored so pots and
    qualifying seeding are deterministic and never recomputed from a live
    table. A seeded club not named in the authored order takes the next score
    below its association's last named club.
    """
    by_name = {str(c.get("name", "")): c for c in snapshot["clubs"]}
    ranking: dict[str, float] = {}
    for iso, names in CONMEBOL_RANKING.items():
        score = 1000.0
        for name in names:
            club = by_name.get(name)
            if club is None:
                continue
            ranking[str(club["id"])] = round(score, 1)
            score -= 1.0
        floor = max(score, 1.0)
        for club in snapshot["clubs"]:
            cid = str(club.get("competition_id", ""))
            if str(club.get("country", "")) == iso and str(club["id"]) not in ranking:
                if cid in CONMEBOL_ASSOCIATION_LEAGUE.values() or cid in CONMEBOL_COMPETITIONS:
                    ranking[str(club["id"])] = round(floor, 1)
                    floor = max(floor - 1.0, 1.0)
    snapshot["conmebol_ranking"] = ranking


def cmd_seed_conmebol(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    snapshot = upgrade(snapshot)
    seed_conmebol(snapshot)
    snapshot = remap_ids(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    for cid in CONMEBOL_COMPETITIONS:
        roles: dict[str, int] = {}
        for row in snapshot["members"]:
            if row["competition_id"] == cid:
                roles[row["role"]] = roles.get(row["role"], 0) + 1
        print(f"{cid}: {sum(roles.values())} entrants {roles}")
    return 0


def seed_afc(snapshot: dict) -> dict:
    """Add ACL Elite and ACL Two, the 53 authored clubs and the frozen 2026/27 field.

    Japan, South Korea and Australia enter seeded league clubs; the other 21
    associations enter authored stubs, twelve of them with their real EA FC
    sheet squads. Every club is minted here, never at runtime. Ships the
    season-one `competition_member` rows (role = entry round), each entrant's
    authored association order (`afc_order`) and the 2025/26 title holders.
    """
    for cid, spec in AFC_COMPETITIONS.items():
        row = {
            "id": cid, "name": spec["name"], "short_name": spec["short_name"],
            "country": spec["country"], "espn": "",
            "rules": dict(json.loads(json.dumps(spec["rules"])), kind=spec["kind"],
                          confederation=spec["confederation"]),
        }
        existing = next((c for c in snapshot["competitions"] if str(c["id"]) == cid), None)
        if existing is None:
            snapshot["competitions"].append(row)
        else:
            existing.update(row)
    _ensure_afc_clubs(snapshot)
    remap_ids(snapshot)
    for name, abbr, _city, _colour, _band, iso, _cid in afc_stub_rows():
        club = next(c for c in snapshot["clubs"] if str(c["name"]) == name
                    and str(c.get("competition_id", "")) in AFC_COMPETITIONS)
        if str(club["id"]) != f"{iso}-{abbr}1":
            raise SystemExit(f"AFC club {name} minted {club['id']}, not {iso}-{abbr}1")
    members: list[dict] = []
    order: list[dict] = []
    for iso, name, slot, kind in afc_slots():
        club = _afc_club(snapshot, iso, name)
        competition_id, role = AFC_SLOT_ENTRY[kind]
        members.append({"competition_id": competition_id, "member_id": str(club["id"]),
                        "role": role})
        order.append({"club_id": str(club["id"]), "association": iso,
                      "zone": afc_zone_of(iso), "slot": slot})
    kept = [m for m in snapshot.get("members", [])
            if str(m.get("competition_id", "")) not in AFC_COMPETITIONS]
    snapshot["members"] = kept + members
    snapshot["afc_order"] = order
    holders = {cid: str(_afc_club(snapshot, iso, name)["id"])
               for cid, (iso, name) in (("ACLE", ("KSA", AFC_HOLDERS["ACLE"])),
                                        ("ACL2", ("JPN", AFC_HOLDERS["ACL2"])))}
    acle = next(c for c in snapshot["competitions"] if str(c["id"]) == "ACLE")
    acle["rules"]["holders_2026"] = holders
    return snapshot


def _afc_club(snapshot: dict, iso: str, name: str) -> dict:
    found = [c for c in snapshot["clubs"]
             if str(c.get("name", "")) == name and str(c.get("country", "")) == iso
             and not str(c.get("reserve_of", ""))]
    if len(found) != 1:
        raise SystemExit(f"AFC entrant {name} ({iso}) resolves to {len(found)} seeded clubs")
    return found[0]


def _ensure_afc_clubs(snapshot: dict) -> None:
    """Mint the 53 authored AFC clubs; the sheet's twelve read real squads."""
    rows = afc_stub_rows()
    names = {row[0] for row in rows}
    ids = {f"{row[5]}-{row[1]}1" for row in rows}
    snapshot["clubs"] = [c for c in snapshot["clubs"]
                         if str(c.get("competition_id", "")) not in AFC_COMPETITIONS]
    for club in snapshot["clubs"]:
        if str(club.get("name", "")) in names or str(club["id"]) in ids:
            raise SystemExit(f"AFC authored club collides with seeded {club['id']} "
                             f"({club.get('name', '')})")
    seeded = {(str(p.get("date_of_birth", "")), _surname_initial(str(p["name"]))[0])
              for c in snapshot["clubs"] for p in c.get("players", [])
              if str(p.get("date_of_birth", ""))}
    sheet = [r for r in sheet_rows()
             if (str(r.get("dob") or "").strip(),
                 _surname_initial(str(r.get("short_name") or ""))[0]) not in seeded]
    on = str(AFC_COMPETITIONS["ACLE"]["rules"]["season_start"])
    taken = {str(p["id"]) for c in snapshot["clubs"] for p in c.get("players", [])}
    for name, abbr, city, colour, band, iso, cid in rows:
        club = _uefa_stub_club(cid, iso, name, abbr, city, band)
        club["region"] = iso
        club["color"] = colour
        club["color_dark"] = _shade(colour, 0.62)
        club["color_light"] = _shade(colour, 1.35)
        club["text"] = _ink(colour)
        for player in club["players"]:
            player["nationality"] = AFC_NATIONALITY[iso]
        sheet_club = AFC_SHEET_CLUBS.get(name, "")
        if sheet_club != "":
            club["sheet_club"] = sheet_club
            club["players"] = _afc_sheet_squad(sheet, club, sheet_club, band, iso, on, taken)
        snapshot["clubs"].append(club)


def _afc_sheet_squad(sheet: list[dict], club: dict, sheet_club: str, band: int, iso: str,
                     on: str, taken: set[str]) -> list[dict]:
    """A sheet club's real squad, every card derived from its own sheet row."""
    entries = {}
    for row in sheet:
        if str(row.get("club_name") or "").strip() != sheet_club:
            continue
        entry = sheet_player(row)
        if entry is not None:
            entries[(entry["short_name"], entry["dob"])] = entry
    players = _sheet_squad(sheet, sheet_club, band, str(club["id"]), AFC_FOREIGN,
                           AFC_NATIONALITY[iso], on)
    if len(players) < 18:
        raise SystemExit(f"AFC sheet club {sheet_club} ships only {len(players)} players")
    for p in players:
        p["id"] = player_id_for("", str(club["name"]), str(p["name"]), taken)
        taken.add(str(p["id"]))
        p["club_base"] = float(band)
        entry = entries.get((str(p["name"]), str(p.get("date_of_birth", ""))))
        if entry is not None:
            p["subs"], p["extras"], p["ratings_matched"] = entry["subs"], entry["extras"], 1
        else:
            p["subs"] = fc_ratings.synthesize(float(band), str(p["role"]), _wobble(str(p["name"])))
            p["extras"] = {"potential": 0, "weak_foot": 0, "skill_moves": 0, "work_rate": "",
                           "play_styles": "", "traits": "", "international_reputation": 1}
        card = _card_from_subs(p["subs"], str(p["role"]),
                               int(p["extras"]["international_reputation"]))
        for attr in PLAYER_ATTRS:
            p[attr] = int(card[attr])
        p["gk"] = card["gk"]
    return players


def cmd_seed_afc(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    snapshot = upgrade(snapshot)
    seed_afc(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    for cid in AFC_COMPETITIONS:
        roles: dict[str, int] = {}
        for row in snapshot["members"]:
            if row["competition_id"] == cid:
                roles[row["role"]] = roles.get(row["role"], 0) + 1
        print(f"{cid}: {sum(roles.values())} entrants {roles}")
    problems = afc_problems(snapshot)
    if problems:
        print("\n".join(f"FAIL {p}" for p in problems), file=sys.stderr)
        return 1
    return 0


def seed_south_american_cups(snapshot: dict) -> dict:
    """Add the four South American cups, their lower-tier stubs and entry pools.

    Copa do Brasil (92) = 20 Série A + 20 Série B + 52 authored lower-tier stubs;
    the 20 league clubs enter at R3 and the 72 lower clubs at R1. Copa Argentina
    (64) = 30 Primera División + 15 of the 36 Primera Nacional + 19 authored
    stubs, all at R1. The Supercopa Rei and Supercopa Argentina are two-club
    neutral one-offs from the frozen 2026 champions. Every pool keeps its own
    competition's clubs distinct, so no club holds two entries.
    """
    for cid, spec in CONMEBOL_CUPS.items():
        row = {
            "id": cid, "name": spec["name"], "short_name": spec["short_name"],
            "country": spec["country"], "espn": "",
            "rules": dict(spec["rules"], kind=spec["kind"]),
        }
        existing = next((c for c in snapshot["competitions"] if str(c["id"]) == cid), None)
        if existing is None:
            snapshot["competitions"].append(row)
        else:
            existing.update(row)
    _ensure_sa_cup_stubs(snapshot)
    for cid in CONMEBOL_CUPS:
        fill_lower_formations(snapshot, cid)
    kept = [m for m in snapshot.get("members", [])
            if str(m.get("competition_id", "")) not in CONMEBOL_CUPS]
    snapshot["members"] = kept + _sa_cup_members(snapshot)
    return snapshot


def _ensure_sa_cup_stubs(snapshot: dict) -> None:
    by_name = {str(c.get("name", "")): c for c in snapshot["clubs"]}
    for country, cup_id, rows in (
            ("Brazil", "CDB", BRA_CUP_STUBS), ("Argentina", "CAR", ARG_CUP_STUBS),
            ("Uruguay", "CAU", URU_CUP_STUBS), ("Ecuador", "CEC", ECU_CUP_STUBS)):
        for name, abbr, city, band in rows:
            if name in by_name:
                continue
            club = _stub_club(cup_id, country, name, abbr, city, 3, "south", band)
            club["id"] = f"STUB-{name}"
            snapshot["clubs"].append(club)
            by_name[name] = club


def _sa_cup_members(snapshot: dict) -> list[dict]:
    by_name = {str(c["name"]): c for c in snapshot["clubs"]}
    by_comp: dict[str, list[dict]] = {}
    for club in snapshot["clubs"]:
        by_comp.setdefault(str(club.get("competition_id", "")), []).append(club)
    members: list[dict] = []

    def add(cup_id: str, club: dict, role: str) -> None:
        members.append({"competition_id": cup_id, "member_id": str(club["id"]), "role": role})

    def ordered(cid: str, count: int) -> list[dict]:
        pool = sorted(by_comp.get(cid, []), key=lambda c: str(c["name"]))
        return pool[:count]

    ## Copa do Brasil: 92 clubs. The 12 strongest Série A clubs enter at R3 (the
    ## Libertadores giants); the other 28 league clubs join the 52 lower-tier
    ## stubs at R1 (80 clubs -> 40 ties). R2 takes the 40 winners (20 ties), and
    ## R3 is those 20 winners plus the 12 seeds (16 ties).
    seeded = _brazil_seed_clubs(snapshot, 12)
    seeded_ids = {str(c["id"]) for c in seeded}
    for club in seeded:
        add("CDB", club, "R3")
    for cid in ("BSA", "BSB"):
        for club in by_comp.get(cid, []):
            if str(club["id"]) not in seeded_ids:
                add("CDB", club, "R1")
    for name, _abbr, _city, _band in BRA_CUP_STUBS:
        add("CDB", by_name[name], "R1")

    ## Copa Argentina: 30 APD + 15 APN (top half of the sorted zone) + 19 stubs.
    for club in by_comp.get("APD", []):
        add("CAR", club, "R1")
    for club in ordered("APN", 15):
        add("CAR", club, "R1")
    for name, _abbr, _city, _band in ARG_CUP_STUBS:
        add("CAR", by_name[name], "R1")

    ## Copa Colombia: the bottom eight Primera B clubs (seed order) open at R1;
    ## Primera A and the top eight of Primera B wait at the round of 32 (R2).
    lower = by_comp.get("CPB", [])
    for club in by_comp.get("CPA", []) + lower[:8]:
        add("CCO", club, "R2")
    for club in lower[8:]:
        add("CCO", club, "R1")
    ## Copa AUF Uruguay, Copa Ecuador and Copa Chile: both tiers plus any
    ## authored lower-tier stubs, all at R1.
    for cup_id, tiers, stubs in (("CAU", ("URU1", "URU2"), URU_CUP_STUBS),
                                 ("CEC", ("ECU1", "ECU2"), ECU_CUP_STUBS),
                                 ("CCH", ("CHI1", "CHI2"), ())):
        for cid in tiers:
            for club in by_comp.get(cid, []):
                add(cup_id, club, "R1")
        for name, _abbr, _city, _band in stubs:
            add(cup_id, by_name[name], "R1")

    ## Supercopa Rei: Série A 2026 champion v Copa do Brasil winner (priors).
    for name in ("Palmeiras", "Cruzeiro"):
        add("SCB", by_name[name], "F")
    ## Supercopa Argentina: Primera División champion v Copa Argentina winner.
    for name in ("River Plate", "Boca Juniors"):
        add("SCA", by_name[name], "F")
    return members


def _brazil_seed_clubs(snapshot: dict, count: int) -> list[dict]:
    """The `count` Brazilian clubs that enter the Copa do Brasil at R3.

    They are the Brazilian clubs holding a Libertadores group-stage entry — the
    strongest 2026 Brazilian sides, by the frozen CONMEBOL ranking — read from
    the already-built `LIB` membership. No club is invented; the order is the
    ranking score, high first.
    """
    lib_gs = {str(m["member_id"]) for m in snapshot.get("members", [])
              if str(m.get("competition_id", "")) == "LIB"
              and str(m.get("role", "")) == "GS"}
    by_id = {str(c["id"]): c for c in snapshot["clubs"]}
    ranking = snapshot.get("conmebol_ranking", {})
    ranked = [by_id[cid] for cid in lib_gs
              if cid in by_id and str(by_id[cid].get("country", "")) == "BRA"]
    ranked.sort(key=lambda c: -float(ranking.get(str(c["id"]), 0.0)))
    if len(ranked) >= count:
        return ranked[:count]
    ## Fall back to the strongest Série A clubs not already chosen, by ranking.
    chosen = {str(c["id"]) for c in ranked}
    extra = [c for c in snapshot["clubs"]
             if str(c.get("competition_id", "")) == "BSA" and str(c["id"]) not in chosen]
    extra.sort(key=lambda c: -float(ranking.get(str(c["id"]), 0.0)))
    return (ranked + extra)[:count]


def cmd_seed_sa_cups(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    snapshot = upgrade(snapshot)
    seed_south_american_cups(snapshot)
    snapshot = remap_ids(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    for cid in CONMEBOL_CUPS:
        count = sum(1 for m in snapshot["members"] if m["competition_id"] == cid)
        print(f"{cid}: {count} entrants")
    return 0


def cmd_seed_uefa(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    snapshot = upgrade(snapshot)
    seed_uefa(snapshot)
    snapshot = remap_ids(snapshot)
    _uefa_access_rules(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    for cid in UEFA_COMPETITIONS:
        roles: dict[str, int] = {}
        for row in snapshot["members"]:
            if row["competition_id"] == cid:
                roles[row["role"]] = roles.get(row["role"], 0) + 1
        print(f"{cid}: {sum(roles.values())} entrants {roles}")
    return 0


def cmd_seed(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    targets = list(COMPETITIONS) if args.competition == "all" else [args.competition]
    snapshot["season_label"] = f"{args.season}-{str(args.season + 1)[2:]}"
    for cid in targets:
        spec = spec_for(cid)
        snapshot = upgrade(snapshot)
        existing = next((c for c in snapshot["competitions"]
                         if str(c.get("id")) == cid), None)
        if existing is None:
            snapshot["competitions"].append({
                "id": cid, "name": spec["name"], "short_name": spec["short_name"],
                "country": spec["country"], "espn": spec["espn"], "rules": spec["rules"],
            })
        else:
            existing["name"] = spec["name"]
            existing["short_name"] = spec["short_name"]
            existing["country"] = spec["country"]
            existing["espn"] = spec["espn"]
            merged = dict(existing.get("rules", {}))
            merged.update(spec["rules"])
            existing["rules"] = merged
        if spec.get("source") == "wikipedia":
            seed_spanish_lower(cid, snapshot)
        elif spec.get("source") == "portugal":
            seed_portugal_lower(cid, snapshot)
        elif spec.get("source") == "belgium":
            seed_belgium_lower(cid, snapshot)
        elif spec.get("source") == "turkey":
            seed_turkey_lower(cid, snapshot)
        elif spec.get("source") == "greece":
            seed_greece_lower(cid, snapshot, args.season)
        elif spec.get("source") == "czech":
            seed_czech_lower(cid, snapshot)
        elif spec.get("source") == "norway":
            seed_norway_lower(cid, snapshot, args.season)
        elif spec.get("source") == "austria":
            seed_austria_lower(cid, snapshot, args.season)
        elif spec.get("source") == "poland":
            seed_poland_lower(cid, snapshot, args.season)
        elif spec.get("source") == "south_america":
            seed_south_america(cid, snapshot, args.season)
        elif spec.get("source") == "australia":
            seed_australia(cid, snapshot, args.season)
        elif spec.get("source") == "japan":
            seed_japan(cid, snapshot, args.season)
        elif spec.get("source") == "korea":
            seed_korea(cid, snapshot, args.season)
        elif spec.get("source") == "denmark":
            seed_denmark(cid, snapshot, args.season)
        elif spec.get("source") == "sweden":
            seed_sweden(cid, snapshot, args.season)
        elif spec.get("source") == "switzerland":
            seed_switzerland(cid, snapshot, args.season)
        elif spec.get("source") == "israel":
            seed_israel(cid, snapshot, args.season)
        elif spec.get("source") == "scotland":
            seed_scotland(cid, snapshot, args.season)
        elif spec.get("source") == "italy":
            seed_italian_lower(cid, snapshot)
        else:
            seed_competition(cid, args.season, snapshot)
        if cid not in TOP_FLIGHTS:
            fill_lower_formations(snapshot, cid)
        print(f"seeded {cid}: {len(comp_clubs(snapshot, cid))} clubs")
    snapshot = remap_ids(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    return 0


def cmd_fetch(args: argparse.Namespace) -> int:
    if args.source != SOURCE_ESPN:
        raise SystemExit("only --source espn is implemented; do not mix sources in one run")
    snapshot = load(args.snapshot)
    targets = list(COMPETITIONS) if args.competition == "all" else [args.competition]
    snapshot["source"] = "ESPN"
    snapshot["snapshot_date"] = args.date or time.strftime("%Y-%m-%d", time.gmtime())
    snapshot["season_label"] = f"{args.season}-{str(args.season + 1)[2:]}"
    for cid in targets:
        need = CLUB_COUNTS[cid]
        if len(comp_clubs(snapshot, cid)) < need:
            raise SystemExit(f"{cid} has no seeded clubs; run seed --competition {cid} first")
        espn_ids = fetch_table(cid, args.season, snapshot)
        if len(espn_ids) < need:
            raise SystemExit(f"ESPN standings covered {len(espn_ids)} {cid} clubs; expected {need}")
        fixtures = fetch_fixtures(cid, args.season, espn_ids)
        others = [fx for fx in snapshot.get("fixtures", [])
                  if str(fx.get("competition_id", "PL")) != cid]
        snapshot["fixtures"] = others + fixtures
        fetch_players(cid, args.season, snapshot, espn_ids)
        print(f"fetched {cid}: {len(fixtures)} fixtures")
    snapshot = remap_ids(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    print(
        f"snapshot {snapshot['season_label']}: {len(snapshot['table'])} table rows, "
        f"{len(snapshot['fixtures'])} fixtures, {len(snapshot['season_stats'])} season stat lines, "
        f"db_version {snapshot['db_version']}"
    )
    return 0


# ----------------------------------------------------------------- ratings --


def slug_name(name: str) -> str:
    return " ".join(slug(name).split("-"))


def sheet_rows(path: Path = RATINGS_SHEET) -> list[dict]:
    """Read the ratings sheet (the Sofifa-sourced FC card export)."""
    if not path.exists():
        raise SystemExit(
            f"missing the ratings sheet at {path.relative_to(ROOT)}; "
            "export it with the Sofifa scrape (see docs/data.md) and commit it"
        )
    with path.open(newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


def _sheet_int(row: dict, column: str) -> int | None:
    raw = (row.get(column) or "").strip()
    if raw in ("", "nan"):
        return None
    try:
        return int(float(raw.split("+")[0]))
    except ValueError:
        return None


def sheet_player(row: dict) -> dict | None:
    """One sheet row as sub-stats plus card extras, or None if it is short."""
    subs: dict[str, int] = {}
    for key, column in SHEET_COLUMNS.items():
        value = _sheet_int(row, column)
        if value is None:
            return None
        subs[key] = value
    extras = {
        "potential": _sheet_int(row, "potential") or 0,
        "weak_foot": _sheet_int(row, "weak_foot") or 0,
        "skill_moves": _sheet_int(row, "skill_moves") or 0,
        "work_rate": str(row.get("work_rate") or "").strip(),
        "play_styles": str(row.get("player_tags") or "").replace("\xa0", " ").strip(),
        "traits": str(row.get("player_traits") or "").strip(),
        "international_reputation": _sheet_int(row, "international_reputation") or 1,
    }
    positions = [
        part.strip().upper()
        for part in str(row.get("player_positions") or "").split(",")
        if part.strip()
    ]
    return {
        "player_id": str(row.get("player_id") or ""),
        "subs": subs,
        "extras": extras,
        "positions": positions,
        "overall": _sheet_int(row, "overall") or 0,
        "club": str(row.get("club_name") or "").strip(),
        "short_name": str(row.get("short_name") or "").strip(),
        "long_name": str(row.get("long_name") or "").strip(),
        "dob": str(row.get("dob") or "").strip(),
    }


def _name_key(text: str) -> str:
    return slug_name(text).replace(" ", "")


def _surname_initial(text: str) -> tuple[str, str]:
    words = slug_name(text).split()
    if not words:
        return "", ""
    return words[-1], (words[0][0] if len(words) > 1 else "")


def match_club(club: dict, by_club: dict[str, list[dict]]) -> str:
    """The sheet club name a shipped club's squad is read from."""
    wanted = CLUB_ALIASES.get(str(club["name"]), str(club["name"]))
    key = slug_name(wanted)
    if key in by_club:
        return key
    return ""


def _sheet_club_full_name(row: dict, player: dict) -> str:
    return _matched_full_name({"long_name": row.get("long_name") or ""}, player)


def _backfill_sheet_club_names(club: dict, rows: list[dict]) -> None:
    """Restore a sheet-built squad's full names from its own sheet rows."""
    by_name: dict[str, list[dict]] = {}
    for row in rows:
        short = str(row.get("short_name") or "").strip()
        if short:
            by_name.setdefault(short, []).append(row)
    for player in club.get("players", []):
        name = str(player.get("name") or "")
        dob = str(player.get("date_of_birth") or "").strip()
        candidates = by_name.get(name, [])
        row = next(
            (r for r in candidates if str(r.get("dob") or "").strip() == dob), None)
        if row is None and len(candidates) == 1:
            row = candidates[0]
        if row is not None:
            player["full_name"] = _sheet_club_full_name(row, player)


def remap_ratings(snapshot: dict, sheet: list[dict]) -> dict:
    """Derive every player's card from a sub-stat sheet; synthesize the rest."""
    by_club: dict[str, list[dict]] = {}
    by_sheet_club: dict[str, list[dict]] = {}
    by_dob: dict[str, list[dict]] = {}
    by_name: dict[str, list[dict]] = {}
    by_surname: dict[str, list[tuple[str, dict]]] = {}
    parsed: list[dict] = []
    for row in sheet:
        sheet_club = str(row.get("club_name") or "").strip()
        if sheet_club:
            by_sheet_club.setdefault(sheet_club, []).append(row)
        entry = sheet_player(row)
        if entry is None:
            continue
        parsed.append(entry)
        if entry["club"]:
            by_club.setdefault(slug_name(entry["club"]), []).append(entry)
        if entry["dob"]:
            by_dob.setdefault(entry["dob"], []).append(entry)
        by_name.setdefault(_name_key(entry["short_name"]), []).append(entry)
        surname, initial = _surname_initial(entry["short_name"])
        if surname:
            by_surname.setdefault(surname, []).append((initial, entry))
    if not parsed:
        raise SystemExit("the ratings sheet carried no usable player row")

    for club in snapshot["clubs"]:
        if is_synthesized_club(club):
            _apply_synthesized_names(club)
        for player in club["players"]:
            player["name"] = " ".join(str(player.get("name") or "").split())
        sheet_club = str(club.get("sheet_club") or "").strip()
        if sheet_club:
            _backfill_sheet_club_names(club, by_sheet_club.get(sheet_club, []))

    taken: set[str] = set()
    assigned: dict[str, dict] = {}
    matched: dict[str, int] = {}
    totals: dict[str, int] = {}
    xi_matched: dict[str, int] = {}
    xi_totals: dict[str, int] = {}
    squad_rows: list[tuple[dict, list[dict], bool]] = []
    for club in snapshot["clubs"]:
        competition_id = str(club.get("competition_id", "PL"))
        synthesized = is_synthesized_club(club)
        key = match_club(club, by_club)
        options = by_club.get(key, []) if key else []
        if int(club.get("stub", 0)) or synthesized:
            options = []
        if club.get("sheet_club"):
            continue
        squad_rows.append((club, options, synthesized))
        for player in club["players"]:
            starter = str(player.get("squad")) != "bench"
            totals[competition_id] = totals.get(competition_id, 0) + 1
            if starter:
                xi_totals[competition_id] = xi_totals.get(competition_id, 0) + 1
    for club, options, synthesized in squad_rows:
        if synthesized:
            continue
        for player in club["players"]:
            row = _lookup_local(player, options, taken)
            if row is not None:
                taken.add(row["player_id"])
                assigned[str(player["id"])] = row
    for club, options, synthesized in squad_rows:
        if synthesized or int(club.get("stub", 0)):
            continue
        for player in club["players"]:
            if str(player["id"]) in assigned:
                continue
            row = _lookup_anywhere(player, by_dob, by_name, taken, by_surname)
            if row is not None:
                taken.add(row["player_id"])
                assigned[str(player["id"])] = row
    for club in snapshot["clubs"]:
        if not int(club.get("stub", 0)):
            _rating_band(str(club.get("competition_id", "PL")))
    derived: dict[str, list[int]] = {}
    for club, options, synthesized in squad_rows:
        competition_id = str(club.get("competition_id", "PL"))
        stub = bool(int(club.get("stub", 0)))
        for player in club["players"]:
            starter = str(player.get("squad")) != "bench"
            row = assigned.get(str(player["id"]))
            role = str(player["role"])
            if row is not None:
                player["subs"] = row["subs"]
                player["extras"] = row["extras"]
                player["name"] = str(player.get("name") or "")
                player["full_name"] = _matched_full_name(row, player)
                player["ratings_matched"] = 1
                intl_rep = int(row["extras"]["international_reputation"])
                matched[competition_id] = matched.get(competition_id, 0) + 1
                if starter:
                    xi_matched[competition_id] = xi_matched.get(competition_id, 0) + 1
                if not stub:
                    player.pop("club_base", None)
                card = _card_from_subs(player["subs"], role, intl_rep)
                for attr in PLAYER_ATTRS:
                    player[attr] = int(card[attr])
                player["gk"] = card["gk"]
                if not stub:
                    derived.setdefault(str(club["id"]), []).append(int(card["ovr"]))
            elif stub:
                authored = player.get("subs")
                if not authored:
                    raise SystemExit(
                        f"{club['id']}/{player['id']}: a stub player needs authored subs")
                player["subs"] = authored
                player["extras"] = {
                    "potential": 0, "weak_foot": 0, "skill_moves": 0, "work_rate": "",
                    "play_styles": "", "traits": "", "international_reputation": 1,
                }
                player["ratings_matched"] = 0
                if not str(player.get("full_name") or "").strip():
                    player["full_name"] = _preferred_full_name(player)
                card = _card_from_subs(player["subs"], role, 1)
                for attr in PLAYER_ATTRS:
                    player[attr] = int(card[attr])
                player["gk"] = card["gk"]
    for club, options, synthesized in squad_rows:
        if int(club.get("stub", 0)):
            continue
        competition_id = str(club.get("competition_id", "PL"))
        high, low = _rating_band(competition_id)
        anchor = _club_base(snapshot, club, derived.get(str(club["id"]), []))
        for player in club["players"]:
            if assigned.get(str(player["id"])) is not None:
                continue
            role = str(player["role"])
            wobble = _wobble(str(player["name"]))
            target = _clamp(fc_ratings.half_up(anchor) + wobble, int(low), int(high))
            player["club_base"] = anchor
            player["subs"] = fc_ratings.synthesize_for(target, role, wobble)
            player["extras"] = {
                "potential": 0, "weak_foot": 0, "skill_moves": 0, "work_rate": "",
                "play_styles": "", "traits": "", "international_reputation": 1,
            }
            player["ratings_matched"] = 0
            if not str(player.get("full_name") or "").strip():
                player["full_name"] = _preferred_full_name(player)
            card = _card_from_subs(player["subs"], role, 1)
            for attr in PLAYER_ATTRS:
                player[attr] = int(card[attr])
            player["gk"] = card["gk"]
    for club in snapshot["clubs"]:
        for player in club.get("players", []):
            if not str(player.get("full_name") or "").strip():
                player["full_name"] = _preferred_full_name(player)
    return {
        "matched": matched,
        "totals": totals,
        "xi_matched": xi_matched,
        "xi_totals": xi_totals,
        "cover": {
            cid: (matched.get(cid, 0) / totals[cid] if totals.get(cid) else 0.0)
            for cid in totals
        },
        "xi_cover": {
            cid: (xi_matched.get(cid, 0) / xi_totals[cid] if xi_totals.get(cid) else 0.0)
            for cid in xi_totals
        },
    }


def _same_person(player: dict, row: dict) -> bool:
    """Two dates of birth that disagree are two different footballers."""
    dob = str(player.get("date_of_birth", ""))
    if dob and row["dob"] and dob != row["dob"]:
        return False
    return True


def _card_fits(player: dict, row: dict) -> bool:
    """Does this sheet person's card plausibly derive to the role this squad lists?

    The identity check that survives a coincidental birthday: derive the card
    from the row's sub-stats under this player's own role and compare it with the
    overall the sheet printed. A defender handed a striker's sheet derives a
    dozen points short, so the pair cannot be the same man.
    """
    printed = int(row.get("overall") or 0)
    if printed <= 0:
        return True
    role = str(player.get("role", ""))
    return abs(fc_ratings.overall(row["subs"], role, 1) - printed) <= 5


def _same_line(player: dict, row: dict) -> bool:
    return compatible(str(player.get("role", "")), row["positions"])


def _surname_open(player: dict, row: dict) -> bool:
    surname, initial = _surname_initial(str(player["name"]))
    other_surname, other_initial = _surname_initial(row["short_name"])
    if other_surname != surname:
        return False
    return initial == "" or other_initial == initial


def _lookup_local(player: dict, options: list[dict], taken: set[str]) -> dict | None:
    """The row in this club's own squad that is this player, if any.

    A squad-level birthday is the strongest reading there is; then the printed
    name; then a surname and initial that this club carries exactly once. Every
    candidate has to read as this player's line of the pitch.
    """
    dob = str(player.get("date_of_birth", ""))
    if dob:
        found = _free(
            [row for row in options if row["dob"] == dob and _same_line(player, row)], taken)
        if found is not None:
            return found
    key = _name_key(str(player["name"]))
    found = _free(
        [row for row in options
         if _name_key(row["short_name"]) == key and _same_line(player, row)], taken)
    if found is not None:
        return found
    if _surname_initial(str(player["name"]))[0] == "":
        return None
    surnames = [row for row in options if _surname_open(player, row) and _same_line(player, row)]
    return _free(surnames, taken) if len(surnames) == 1 else None


def _lookup_anywhere(
    player: dict,
    by_dob: dict[str, list[dict]],
    by_name: dict[str, list[dict]],
    taken: set[str],
    by_surname: dict[str, list[tuple[str, dict]]] | None = None,
) -> dict | None:
    """A sheet row for a player this club does not carry — a transfer, usually.

    Name first: a printed name is that man. Then the birthday, read only where a
    surname or the card itself corroborates the role — a shared birthday alone has
    already handed a centre-back a winger's sheet in this repo. Last, a surname
    and initial the whole sheet carries exactly once.
    """
    key = _name_key(str(player["name"]))
    dob = str(player.get("date_of_birth", ""))
    named = [row for row in by_name.get(key, [])
             if _same_line(player, row)]
    if named:
        same_dob = [row for row in named if dob and row["dob"] == dob]
        if same_dob:
            return same_dob[0]
        return _free(named, taken)
    if dob:
        born = [row for row in by_dob.get(dob, []) if _same_line(player, row)]
        named_born = [row for row in born if _surname_open(player, row)]
        found = _free(named_born, taken) if named_born else _free(
            [row for row in born if _card_fits(player, row)], taken)
        if found is not None:
            return found
    surname, initial = _surname_initial(str(player["name"]))
    if surname == "":
        return None
    if by_surname is not None:
        near = [
            row for row_initial, row in by_surname.get(surname, [])
            if (initial == "" or row_initial == initial) and _same_line(player, row)
        ]
    else:
        near = [
            row for rows in by_name.values() for row in rows
            if _surname_open(player, row) and _same_line(player, row)
        ]
    if len(near) == 1:
        return _free(near, taken)
    return None


def _free(rows: list[dict], taken: set[str]) -> dict | None:
    for row in rows:
        if row["player_id"] not in taken:
            return row
    return None


def _rating_band(competition_id: str) -> tuple[float, float]:
    """The (high, low) overall band a competition declares in COMPETITIONS."""
    spec = COMPETITIONS.get(str(competition_id))
    strength = spec.get("strength") if isinstance(spec, dict) else None
    if not strength or len(strength) != 2:
        raise SystemExit(
            f"{competition_id}: no strength band in COMPETITIONS for a non-stub club")
    high, low = strength
    return float(high), float(low)


def _club_base(
    snapshot: dict, club: dict, matched_overalls: list[int] | None = None
) -> float:
    """The anchor a synthesized squad is rated around.

    A club with at least five matched players anchors on their median overall,
    clamped to its competition's strength band. A sparse club follows the band
    through its table place; a club with no table row sits at the midpoint.
    """
    competition_id = str(club.get("competition_id", "PL"))
    high, low = _rating_band(competition_id)
    low_i, high_i = int(low), int(high)
    matched = matched_overalls or []
    if len(matched) >= 5:
        return float(_clamp(statistics.median(matched), low_i, high_i))
    positions: dict[str, int] = {}
    sizes: dict[str, int] = {}
    for row in snapshot.get("table", []):
        position = int(row.get("position", 0))
        club_id = str(row.get("club_id", ""))
        if position <= 0 or not club_id:
            continue
        positions[club_id] = position
        cid = str(row.get("competition_id", "PL"))
        if position > sizes.get(cid, 0):
            sizes[cid] = position
    position = positions.get(str(club["id"]), 0)
    if position <= 0:
        return float(_clamp((high + low) / 2.0, low_i, high_i))
    size = sizes.get(competition_id) or int(CLUB_COUNTS.get(competition_id, 20))
    size = max(size, 2)
    fallback = high - float(position - 1) * ((high - low) / float(size - 1))
    return float(_clamp(fallback, low_i, high_i))


def cmd_ratings(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    sheet = sheet_rows(Path(args.sheet))
    report = remap_ratings(snapshot, sheet)
    snapshot["ratings_source"] = (
        "Sofifa-sourced EA FC 26 player sheet "
        f"({Path(args.sheet).name}), every card derived from sub-stats"
    )
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    for competition_id in sorted(report["totals"]):
        cover = report["cover"][competition_id]
        xi = report["xi_cover"].get(competition_id, 0.0)
        print(
            f"ratings {competition_id}: XI {report['xi_matched'].get(competition_id, 0)}"
            f"/{report['xi_totals'].get(competition_id, 0)} ({xi:.1%}), "
            f"squad {report['matched'].get(competition_id, 0)}"
            f"/{report['totals'][competition_id]} ({cover:.1%})"
        )
    short = [
        f"{cid} XI {report['xi_cover'].get(cid, 0.0):.1%} < {gate:.0%}"
        for cid, gate in RATINGS_GATE.items()
        if report["xi_cover"].get(cid, 0.0) < gate
    ]
    if short:
        print("FAIL the top leagues' XIs did not reach the match gate: " + ", ".join(short),
              file=sys.stderr)
        return 1
    print(f"ratings: {len(sheet)} sheet rows, db_version {snapshot['db_version']}")
    return 0


def backfill_names(snapshot: dict, sheet: list[dict]) -> dict:
    """Re-synthesize synthesized squads and backfill real players' full names."""
    report = remap_ratings(snapshot, sheet)
    for club in snapshot["clubs"]:
        for player in club.get("players", []):
            if not str(player.get("full_name") or "").strip():
                player["full_name"] = _preferred_full_name(player)
    return report


def cmd_backfill_names(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    sheet = sheet_rows(Path(args.sheet))
    report = backfill_names(snapshot, sheet)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    if args.build:
        summary = build_db(snapshot)
        print(
            f"seed {SEED_DB.relative_to(ROOT)}: {summary['competitions']} competitions, "
            f"{summary['clubs']} clubs, {summary['players']} players, {summary['bytes']} bytes, "
            f"db_version {snapshot['db_version']}"
        )
    players = sum(len(club.get("players", [])) for club in snapshot["clubs"])
    print(
        f"backfill-names: {report['matched'].get('PL', 0)} PL matches, "
        f"{players} players, db_version {snapshot['db_version']}"
    )
    return 0


# -------------------------------------------------------------------- build --


def load_nationalities(path: Path = NATIONALITIES) -> dict:
    """The one published nationality table: name and code resolve to one code."""
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{path}: the nationality table is missing")
    except json.JSONDecodeError as error:
        raise SystemExit(f"{path}: not valid JSON ({error})")
    rows = document.get("rows") if isinstance(document, dict) else None
    if not isinstance(rows, list):
        raise SystemExit(f"{path}: expected a 'rows' array")
    by_name: dict[str, str] = {}
    codes: set[str] = set()
    for row in rows:
        code = str(row.get("code", ""))
        if code:
            codes.add(code)
        by_name[str(row.get("name", "")).lower()] = code
        if code:
            by_name[code.lower()] = code
    for alias, name in NATIONALITY_ALIASES.items():
        target = str(name).lower()
        if target in by_name:
            by_name[alias.lower()] = by_name[target]
    return {"by_name": by_name, "codes": codes}


def nationality_code(value: str, table: dict) -> str:
    key = str(value or "").strip().lower()
    if key == "":
        return ""
    return str(table["by_name"].get(key, ""))


def resolves(value: str, table: dict) -> bool:
    """A non-blank string is valid when its name or code is in the published table."""
    key = str(value or "").strip().lower()
    return key != "" and key in table["by_name"]


def clean_nationalities(snapshot: dict, table: dict) -> dict:
    """Every blank nationality becomes Stateless; unused. Every other string must resolve."""
    blank = 0
    unmapped: dict[str, int] = {}
    for club in snapshot.get("clubs", []):
        for player in club.get("players", []):
            value = str(player.get("nationality", "") or "").strip()
            if value == "":
                player["nationality"] = STATELESS
                blank += 1
                continue
            if not resolves(value, table):
                unmapped[value] = unmapped.get(value, 0) + 1
    return {"blank": blank, "unmapped": unmapped}


def audit_nationalities(snapshot: dict, table: dict) -> list[str]:
    problems: list[str] = []
    for club in snapshot.get("clubs", []):
        for player in club.get("players", []):
            value = str(player.get("nationality", "") or "")
            if value.strip() == "":
                problems.append(f"{player.get('id', '?')}: blank nationality in the seed")
            elif not resolves(value, table):
                problems.append(f"{player.get('id', '?')}: {value!r} is not in the table")
    return problems


def cmd_clean(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    table = load_nationalities()
    result = clean_nationalities(snapshot, table)
    if result["unmapped"]:
        listing = ", ".join(f"{name}={count}" for name, count in sorted(result["unmapped"].items()))
        raise SystemExit(f"unmapped nationalities remain: {listing}")
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    print(f"cleaned {result['blank']} blank nationalities to {STATELESS}; "
          f"db_version {snapshot['db_version']}")
    return 0


def build_db(snapshot: dict) -> dict:
    table = load_nationalities()
    cleaned = clean_nationalities(snapshot, table)
    if cleaned["unmapped"]:
        listing = ", ".join(f"{name}={count}" for name, count in sorted(cleaned["unmapped"].items()))
        raise SystemExit(f"the snapshot carries nationalities outside the table: {listing}")
    competitions = snapshot["competitions"]
    primary = competitions[0]
    meta = {
        "schema_version": str(SCHEMA_VERSION),
        "db_version": str(snapshot["db_version"]),
        "season_label": snapshot["season_label"],
        "snapshot_date": snapshot["snapshot_date"],
        "source": snapshot["source"],
        "ratings_source": snapshot.get("ratings_source", ""),
        "league_name": primary["name"],
        "competition_ids": ",".join(str(c["id"]) for c in competitions),
        "referee": snapshot.get("referee", ""),
    }
    SEED_DB.unlink(missing_ok=True)
    con = sqlite3.connect(SEED_DB)
    con.executescript(SCHEMA)
    con.executemany("INSERT INTO metadata VALUES (?, ?)", meta.items())
    reserves = reserve_clubs(snapshot)
    all_clubs = list(snapshot["clubs"]) + reserves
    for comp in competitions:
        con.execute(
            "INSERT INTO competition (id, name, short_name, season_label, country, rules) "
            "VALUES (?, ?, ?, ?, ?, ?)",
            (comp["id"], comp["name"], comp["short_name"], snapshot["season_label"],
             comp.get("country", ""), json.dumps(comp.get("rules", {}), sort_keys=True)),
        )
    for club in all_clubs:
        comp_id = str(club.get("competition_id", primary["id"]))
        style = club.get("style", {})
        con.execute(
            "INSERT INTO club VALUES (" + ",".join("?" * 36) + ")",
            (
                club["id"], comp_id, str(club.get("country", "")),
                club["name"], club["short"], club["abbr"],
                club.get("nickname", ""), club.get("manager", ""), club["stadium"],
                club["city"], int(club["capacity"]), club["formation"],
                club["color"], club["color_dark"], club["color_light"],
                club["shorts"], club["gk_color"], club["text"],
                *[float(style.get(k, 0.5)) for k in STYLE_KEYS],
                int(club.get("stub", 0)), int(club.get("tier", 0)), str(club.get("region", "")),
                str(club.get("reserve_of", "")),
                str(club.get("preferred_formation", "")),
                str(club.get("second_formation", "")),
                str(club.get("formation_source", "")),
                str(club.get("formation_note", "")),
                json.dumps(club.get("formation_profile", {}) or {}, sort_keys=True),
                json.dumps(club.get("away_kits", []) or [], sort_keys=True),
            ),
        )
        if not int(club.get("stub", 0)):
            con.execute(
                "INSERT INTO competition_member (competition_id, member_kind, member_id, role) "
                "VALUES (?, 'club', ?, 'member');", (comp_id, club["id"]))
        for ord, p in enumerate(club["players"]):
            gk = p.get("gk") or {}
            con.execute(
                "INSERT INTO player VALUES (" + ",".join("?" * 29) + ")",
                (
                    p["id"], club["id"], p["name"],
                    str(p.get("full_name") or p["name"]).strip() or p["name"],
                    int(p["number"]), p["role"], p["pos"],
                    *[int(p[a]) for a in PLAYER_ATTRS], int(p.get("height", 180)),
                    *[int(gk.get(a, 30)) if gk else None for a in GK_ATTRS],
                    p["squad"], ord, p.get("espn_id"), int(p.get("age", 0) or 0),
                    p.get("nationality", ""), p.get("date_of_birth", ""),
                    json.dumps(p.get("subs", {}), sort_keys=True),
                    json.dumps(p.get("extras", {}), sort_keys=True),
                    1 if p.get("ratings_matched") else 0,
                ),
            )
            con.execute(
                "INSERT OR IGNORE INTO competition_member (competition_id, member_kind, member_id, role) "
                "VALUES (?, 'player', ?, 'player');", (comp_id, p["id"]))
    for member in snapshot.get("members", []):
        con.execute(
            "INSERT OR IGNORE INTO competition_member (competition_id, member_kind, member_id, role) "
            "VALUES (?, 'club', ?, ?);",
            (str(member["competition_id"]), str(member["member_id"]), str(member.get("role", "member"))),
        )
    for row in snapshot.get("table", []):
        comp_id = str(row.get("competition_id", primary["id"]))
        con.execute(
            "INSERT INTO table_row VALUES (?,?,?,?,?,?,?,?,?,?)",
            (row["club_id"], comp_id, row["position"], row["played"], row["won"],
             row["drawn"], row["lost"], row["gf"], row["ga"], row["points"]),
        )
    for fx in snapshot.get("fixtures", []):
        comp_id = str(fx.get("competition_id", primary["id"]))
        con.execute(
            "INSERT INTO fixture VALUES (?,?,?,?,?,?,?,?,?)",
            (fx["id"], comp_id, fx["matchday"], fx["kickoff"], fx["home"], fx["away"],
             fx["home_goals"], fx["away_goals"], fx["played"]),
        )
    for s in snapshot.get("season_stats", []):
        con.execute(
            "INSERT INTO season_stat VALUES (?,?,?,?,?,?,?,?,?)",
            (s["player_id"], s["season_label"], s["matches"], s["starts"], s["minutes"],
             s["goals"], s["assists"], s["yellow"], s["red"]),
        )
    for c in snapshot.get("career", []):
        con.execute(
            "INSERT INTO career_stat VALUES (?,?,?,?)",
            (c["player_id"], c["matches"], c["goals"], c["assists"]),
        )
    _insert_uefa_ranking(con, snapshot)
    _insert_conmebol_extras(con, snapshot)
    con.executemany(
        "INSERT OR REPLACE INTO afc_club_order VALUES (?,?,?,?)",
        [(str(r["club_id"]), str(r["association"]), str(r["zone"]), int(r["slot"]))
         for r in snapshot.get("afc_order", [])])
    con.commit()
    clubs = con.execute("SELECT COUNT(*) FROM club").fetchone()[0]
    players = con.execute("SELECT COUNT(*) FROM player").fetchone()[0]
    comps = con.execute("SELECT COUNT(*) FROM competition").fetchone()[0]
    con.close()
    return {"clubs": clubs, "players": players, "competitions": comps, "bytes": SEED_DB.stat().st_size}


def cmd_build(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    summary = build_db(snapshot)
    print(
        f"seed {SEED_DB.relative_to(ROOT)}: {summary['competitions']} competitions, "
        f"{summary['clubs']} clubs, {summary['players']} players, {summary['bytes']} bytes, "
        f"db_version {snapshot['db_version']}"
    )
    return 0


def remap_ids(snapshot: dict) -> dict:
    """Mint the ids the seed ships: country-stable clubs, UUID players.

    One-time and idempotent: a club or player that already carries a valid id
    keeps it, so running the command twice changes nothing. New ids are minted
    in competition-then-club-name order so the same clubs always get the same
    suffixes.
    """
    order = {cid: i for i, cid in enumerate(COMPETITIONS)}
    for cid in list(CONMEBOL_COMPETITIONS) + list(CONMEBOL_CUPS) + list(AFC_COMPETITIONS):
        order.setdefault(cid, len(order))
    clubs = snapshot["clubs"]

    def by_club(club: dict) -> tuple[int, str]:
        return (order.get(str(club.get("competition_id", "PL")), len(order)),
                str(club.get("name", "")))

    club_map: dict[str, str] = {}
    taken_clubs: set[str] = set()
    pending: list[dict] = []
    for club in clubs:
        old = str(club["id"])
        if CLUB_ID_RE.match(old):
            club_map[old] = old
            taken_clubs.add(old)
        else:
            pending.append(club)
    for club in sorted(pending, key=by_club):
        cid = str(club.get("competition_id", "PL"))
        minted = club_id_for(cid, str(club["abbr"]), taken_clubs,
                             str(club.get("country", "")))
        club_map[str(club["id"])] = minted
        taken_clubs.add(minted)

    player_map: dict[str, str] = {}
    taken_players: set[str] = set()
    pending_players: list[tuple[dict, dict]] = []
    for club in clubs:
        for player in club["players"]:
            old = str(player["id"])
            if PLAYER_ID_RE.match(old):
                player_map[old] = old
                taken_players.add(old)
            else:
                pending_players.append((club, player))
    for club, player in sorted(pending_players, key=lambda pair: by_club(pair[0])):
        minted = player_id_for(str(player.get("espn_id", "")), str(club["name"]),
                               str(player["name"]), taken_players)
        player_map[str(player["id"])] = minted
        taken_players.add(minted)

    for club in clubs:
        club["id"] = club_map[str(club["id"])]
        club["country"] = club_country(str(club.get("competition_id", "PL")), str(club["abbr"]),
                                       str(club.get("country", "")))
        for player in club["players"]:
            player["id"] = player_map[str(player["id"])]
    for row in snapshot.get("table", []):
        row["club_id"] = club_map.get(str(row["club_id"]), str(row["club_id"]))
    for member in snapshot.get("members", []):
        member["member_id"] = club_map.get(str(member["member_id"]), str(member["member_id"]))
    for fixture in snapshot.get("fixtures", []):
        for side in ("home", "away"):
            fixture[side] = club_map.get(str(fixture[side]), str(fixture[side]))
    # A stat line can outlive its player (a squad trimmed after a refresh). The
    # line still needs a UUID, so it is detached from the old club-embedded id.
    for stat in snapshot.get("season_stats", []):
        stat["player_id"] = _stat_player_id(str(stat["player_id"]), player_map)
    for career in snapshot.get("career", []):
        career["player_id"] = _stat_player_id(str(career["player_id"]), player_map)
    ranking = snapshot.get("conmebol_ranking")
    if isinstance(ranking, dict):
        snapshot["conmebol_ranking"] = {
            club_map.get(str(club_id), str(club_id)): score
            for club_id, score in ranking.items()}
    return snapshot


def _stat_player_id(old: str, player_map: dict[str, str]) -> str:
    if old in player_map:
        return player_map[old]
    if PLAYER_ID_RE.match(old):
        return old
    return str(uuid.uuid5(PLAYER_NAMESPACE, f"stat:{old}"))


def cmd_remap(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    snapshot = remap_ids(snapshot)
    snapshot["db_version"] = int(snapshot.get("db_version", 1)) + (1 if args.bump_version else 0)
    snapshot["schema_version"] = SCHEMA_VERSION
    save(args.snapshot, snapshot)
    clubs = len(snapshot["clubs"])
    players = sum(len(c["players"]) for c in snapshot["clubs"])
    print(f"remapped {clubs} clubs and {players} players; db_version {snapshot['db_version']}")
    return 0


def _audit_ids(snapshot: dict) -> list[str]:
    problems: list[str] = []
    clubs = snapshot["clubs"]
    club_ids = [str(c["id"]) for c in clubs]
    if len(club_ids) != len(set(club_ids)):
        problems.append("club ids collide across competitions")
    for club in clubs:
        club_id = str(club["id"])
        if club_id == str(club.get("abbr", "")):
            problems.append(f"{club_id}: a club id is never a bare abbreviation")
        match = CLUB_ID_RE.match(club_id)
        if match is None:
            problems.append(f"{club_id}: club id is not {{FIFA country}}-{{abbr}}{{N}}")
            continue
        country = club_country(str(club.get("competition_id", "PL")), str(club["abbr"]),
                               str(club.get("country", "")))
        if match.group(1) != country:
            problems.append(f"{club_id}: club id country is not {country}")
        if match.group(2) != str(club.get("abbr", "")):
            problems.append(f"{club_id}: club id does not carry its abbreviation")
    player_ids = [str(p["id"]) for c in clubs for p in c["players"]]
    if len(player_ids) != len(set(player_ids)):
        problems.append("player ids collide across competitions")
    bad_players = [pid for pid in player_ids if not PLAYER_ID_RE.match(pid)]
    if bad_players:
        problems.append(f"{len(bad_players)} player ids are not UUIDs, first {bad_players[0]}")
    fixture_ids = [str(fx["id"]) for fx in snapshot.get("fixtures", [])]
    if len(fixture_ids) != len(set(fixture_ids)):
        problems.append("fixture ids collide across competitions")
    known_clubs = set(club_ids)
    for row in snapshot.get("table", []):
        if str(row["club_id"]) not in known_clubs:
            problems.append(f"table row names an unknown club {row['club_id']}")
    for fixture in snapshot.get("fixtures", []):
        for side in ("home", "away"):
            if str(fixture[side]) not in known_clubs:
                problems.append(f"fixture {fixture['id']} names an unknown club {fixture[side]}")
    bad_stats = [str(stat["player_id"]) for stat in snapshot.get("season_stats", [])
                 + snapshot.get("career", []) if not PLAYER_ID_RE.match(str(stat["player_id"]))]
    if bad_stats:
        problems.append(f"{len(bad_stats)} stat lines carry no UUID player id, first {bad_stats[0]}")
    return problems


def _audit_card(club_id: str, player: dict) -> list[str]:
    """A snapshot player must ship a full sub-stat sheet and a derived card."""
    problems: list[str] = []
    subs = player.get("subs") or {}
    if not subs:
        return [f"{club_id}/{player['id']}: no sub-stat sheet"]
    missing = [key for key in fc_ratings.load_model()["sub_stats"] if key not in subs]
    if missing:
        problems.append(f"{club_id}/{player['id']}: missing sub-stats {', '.join(missing[:4])}")
        return problems
    extras = player.get("extras") or {}
    if int(extras.get("international_reputation", 0)) < 1:
        problems.append(f"{club_id}/{player['id']}: no international reputation")
    card = _card_from_subs(subs, str(player["role"]), int(extras.get("international_reputation", 1)))
    for attr in PLAYER_ATTRS:
        if int(player.get(attr, -1)) != int(card[attr]):
            problems.append(
                f"{club_id}/{player['id']}: {attr} is {player.get(attr)}, "
                f"derived {card[attr]}"
            )
    stored_gk = player.get("gk") or {}
    for bar in GK_ATTRS:
        if int(stored_gk.get(bar, -1)) != int(card["gk"].get(bar, -2)):
            problems.append(f"{club_id}/{player['id']}: gk.{bar} is not derived")
    return problems


def audit_formation_catalogue(snapshot: dict) -> list[str]:
    problems: list[str] = []
    gd = _teams_gd_catalogue()
    if tuple(sorted(gd)) != tuple(sorted(FORMATION_CATALOGUE)):
        problems.append(
            "the seed catalogue does not match Formations.FORMATIONS "
            f"(seed {sorted(FORMATION_CATALOGUE)} vs gd {sorted(gd)})")
    for label, mapped in FORMATION_LABELS.items():
        if mapped not in FORMATION_CATALOGUE:
            problems.append(f"label {label!r} maps to {mapped!r}, which is off the catalogue")
    for club in snapshot.get("clubs", []):
        for key in ("formation", "preferred_formation", "second_formation"):
            value = str(club.get(key, "") or "")
            if value and value not in FORMATION_CATALOGUE:
                problems.append(f"{club['id']}: {key} {value!r} is off the catalogue")
        preferred = str(club.get("preferred_formation", ""))
        second = str(club.get("second_formation", ""))
        if not str(club.get("superseded_by", "")) and not preferred:
            problems.append(f"{club['id']}: a club names no preferred shape")
        if second and second == preferred:
            problems.append(f"{club['id']}: the second shape equals the preferred")
        comp = str(club.get("competition_id", ""))
        if (comp in TOP_FLIGHTS and int(club.get("stub", 0)) == 0
                and str(club.get("formation_source", "")) not in ("espn", "thin", "override")):
            problems.append(f"{club['id']}: a top-flight club's shape is not sourced "
                            f"({club.get('formation_source', '')!r})")
    return problems


def cmd_verify(args: argparse.Namespace) -> int:
    snapshot = load(args.snapshot)
    table = load_nationalities()
    sheet = sheet_rows(RATINGS_SHEET)
    problems: list[str] = []
    problems.extend(audit_nationalities(snapshot, table))
    problems.extend(audit_formation_catalogue(snapshot))
    problems.extend(australia_verify_problems(snapshot))
    problems.extend(japan_verify_problems(snapshot))
    problems.extend(korea_verify_problems(snapshot))
    problems.extend(denmark_verify_problems(snapshot))
    problems.extend(sweden_verify_problems(snapshot))
    problems.extend(switzerland_verify_problems(snapshot))
    problems.extend(israel_verify_problems(snapshot))
    problems.extend(scotland_verify_problems(snapshot))
    problems.extend(italy_lower_verify_problems(snapshot))
    problems.extend(afc_problems(snapshot))
    constraints_dir = str(ROOT / "tools" / "constraints")
    if constraints_dir not in sys.path:
        sys.path.insert(0, constraints_dir)
    import domain_seed_ratings
    problems.extend(domain_seed_ratings.audit_snapshot(
        snapshot, COMPETITIONS, sys.modules[__name__],
        source_text=Path(__file__).read_text(encoding="utf-8"),
        db_path=SEED_DB, sheet=sheet, check_run=True))
    comps = [str(c["id"]) for c in snapshot["competitions"]]
    if SEED_DB.exists():
        con = sqlite3.connect(SEED_DB)
        meta = dict(con.execute("SELECT key, value FROM metadata").fetchall())
        clubs = con.execute("SELECT COUNT(*) FROM club").fetchone()[0]
        players = con.execute("SELECT COUNT(*) FROM player").fetchone()[0]
        starters = con.execute("SELECT COUNT(*) FROM player WHERE squad='starter'").fetchone()[0]
        comp_rows = [r[0] for r in con.execute("SELECT id FROM competition ORDER BY id;").fetchall()]
        memberships = con.execute("SELECT COUNT(*) FROM competition_member;").fetchone()[0]
        blanks = con.execute(
            "SELECT COUNT(*) FROM player WHERE TRIM(COALESCE(nationality, '')) = '';").fetchone()[0]
        unknown = [row[0] for row in con.execute(
            "SELECT DISTINCT nationality FROM player;").fetchall()
            if not resolves(str(row[0] or ""), table)
            and str(row[0] or "").strip() != ""]
        problems.extend(uefa_prior_problems(snapshot, con))
        con.close()
        if blanks:
            problems.append(f"the shipped seed carries {blanks} blank nationalities; run clean + build")
        if unknown:
            problems.append(f"the shipped seed carries unmapped nationalities: {sorted(unknown)[:10]}")
        if meta.get("db_version") != str(snapshot["db_version"]):
            problems.append("seed db_version does not match the snapshot; run build")
        if meta.get("schema_version") != str(SCHEMA_VERSION):
            problems.append("seed schema_version does not match the tool; run build")
        expected_clubs = len(snapshot["clubs"]) + len(reserve_clubs(snapshot))
        if clubs != expected_clubs:
            problems.append("club count differs from the snapshot plus its reserve stubs")
        if sorted(comp_rows) != sorted(comps):
            problems.append("competition rows differ from the snapshot")
        if memberships < clubs + players // 2:
            problems.append("competition membership rows are missing")
        if starters != 11 * expected_clubs:
            problems.append("every club must ship eleven starters")
        print(f"seed: {len(comp_rows)} competitions, {clubs} clubs, {players} players, "
              f"starters {starters}, metadata {meta}")
    else:
        problems.append(f"missing {SEED_DB.relative_to(ROOT)}; run build")
    known_clubs = {str(c["id"]) for c in snapshot["clubs"]}
    for cid in comps:
        if cid in UEFA_COMPETITIONS or cid in CONMEBOL_COMPETITIONS or cid in AFC_COMPETITIONS:
            for row in snapshot.get("members", []):
                if str(row.get("competition_id", "")) != cid:
                    continue
                if str(row.get("member_id", "")) not in known_clubs:
                    problems.append(f"{cid}: entry {row.get('member_id', '')} has no club")
            continue
        if cid in CUPS or cid in CONMEBOL_CUPS:
            spec = CUPS.get(cid) or CONMEBOL_CUPS[cid]
            roles: dict[str, int] = {}
            for row in snapshot.get("members", []):
                if str(row.get("competition_id", "")) != cid:
                    continue
                roles[str(row.get("role", ""))] = roles.get(str(row.get("role", "")), 0) + 1
                if str(row.get("member_id", "")) not in known_clubs:
                    problems.append(f"{cid}: entry {row.get('member_id', '')} has no club")
            for role, need in spec["rules"].get("entrants", {}).items():
                if roles.get(role, 0) != need:
                    problems.append(f"{cid}: {roles.get(role, 0)} entrants in {role}, expected {need}")
            if cid == "GFC":
                members = [row for row in snapshot.get("members", [])
                           if str(row.get("competition_id", "")) == cid]
                total = len(members)
                if total != 50:
                    problems.append(f"{cid}: {total} field slots, expected 50")
                club_by_id = {str(club["id"]): club for club in snapshot["clubs"]}
                for row in members:
                    club = club_by_id.get(str(row.get("member_id", "")))
                    if club is not None and str(club.get("reserve_of", "")) != "":
                        problems.append(
                            f"{cid}: reserve side {club['id']} entered the Greek Cup")
            continue
        need = CLUB_COUNTS.get(cid, 20)
        clubs = [c for c in comp_clubs(snapshot, cid) if not int(c.get("stub", 0))]
        comp_rules = spec_for(cid)["rules"]
        groups = int(comp_rules.get("groups", 1))
        expect_clubs = need * groups if groups > 1 else need
        if len(clubs) != expect_clubs:
            problems.append(f"{cid}: {len(clubs)} clubs, expected {expect_clubs}")
        table_rows = [r for r in snapshot.get("table", [])
                      if str(r.get("competition_id", "PL")) == cid]
        if len(table_rows) != expect_clubs:
            problems.append(f"{cid}: {len(table_rows)} table rows, expected {expect_clubs}")
        fixtures = [fx for fx in snapshot.get("fixtures", [])
                    if str(fx.get("competition_id", "PL")) == cid]
        if groups > 1:
            if not fixtures:
                problems.append(f"{cid}: no fixtures")
            for club in clubs:
                if not any(str(club["id"]) in (fx["home"], fx["away"]) for fx in fixtures):
                    problems.append(f"{cid}: {club['id']} has no fixture")
            continue
        if _zoned(cid):
            ## A zoned league's fixtures are the two zones' double round robins
            ## plus the interzonal derby; the exact total is the competition's
            ## own, stated on its rules, and `verify` only checks the field is
            ## non-empty and every club plays.
            if not fixtures:
                problems.append(f"{cid}: no fixtures")
            for club in clubs:
                if not any(str(club["id"]) in (fx["home"], fx["away"]) for fx in fixtures):
                    problems.append(f"{cid}: {club['id']} has no fixture")
            continue
        expected_fixtures = seed_fixture_count(cid, need)
        if len(fixtures) != expected_fixtures:
            problems.append(f"{cid}: {len(fixtures)} fixtures, expected {expected_fixtures}")
    for club in snapshot["clubs"]:
        ids = [p["id"] for p in club["players"]]
        if len(ids) != len(set(ids)):
            problems.append(f"{club['id']}: duplicate player ids")
        if sum(1 for p in club["players"] if p["squad"] == "starter") != 11:
            problems.append(f"{club['id']}: needs eleven starters")
        senior = str(club.get("reserve_of", ""))
        if senior != "":
            if senior not in known_clubs:
                problems.append(f"{club['id']}: reserve_of {senior} is not a club")
            else:
                senior_club = next(c for c in snapshot["clubs"] if str(c["id"]) == senior)
                if str(senior_club.get("competition_id", "")) == str(club.get("competition_id", "")):
                    problems.append(f"{club['id']}: shares a tier with senior {senior}")
        for p in club["players"]:
            problems.extend(_audit_card(club["id"], p))
    for comp_id, mapping in RESERVE_OF.items():
        for abbr in mapping:
            for club in snapshot["clubs"]:
                if str(club.get("competition_id", "")) != comp_id \
                        or str(club.get("abbr", "")) != abbr:
                    continue
                if str(club.get("reserve_of", "")) == "":
                    problems.append(f"{club['id']}: a reserve side with no senior club")
    problems.extend(_audit_ids(snapshot))
    if problems:
        print("\n".join(f"FAIL {p}" for p in problems), file=sys.stderr)
        return 1
    print("verify: OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", type=Path, default=SNAPSHOT)
    sub = parser.add_subparsers(dest="cmd", required=True)
    seed = sub.add_parser("seed", help="create a competition's clubs and squads from ESPN")
    seed.add_argument("--competition", default="LL", choices=list(COMPETITIONS) + ["all"])
    seed.add_argument("--season", type=int, default=2026)
    seed.add_argument("--bump-version", action="store_true")
    seed.set_defaults(func=cmd_seed)
    fetch = sub.add_parser("fetch", help="refresh league data from one source")
    fetch.add_argument("--source", default=SOURCE_ESPN)
    fetch.add_argument("--season", type=int, default=2026)
    fetch.add_argument("--competition", default="all", choices=list(COMPETITIONS) + ["all"])
    fetch.add_argument("--date", default="")
    fetch.add_argument("--bump-version", action="store_true")
    fetch.set_defaults(func=cmd_fetch)
    remap = sub.add_parser("remap", help="mint country-stable club ids and UUID player ids")
    remap.add_argument("--bump-version", action="store_true")
    remap.set_defaults(func=cmd_remap)
    cups = sub.add_parser("cups", help="add the cup catalogue, stubs, entry pools and priors")
    cups.add_argument("--season", type=int, default=2026)
    cups.add_argument("--bump-version", action="store_true")
    cups.set_defaults(func=cmd_seed_cups)
    uefa = sub.add_parser("uefa", help="add UCL/UEL/UECL, their entrants and stub clubs")
    uefa.add_argument("--season", type=int, default=2026)
    uefa.add_argument("--bump-version", action="store_true")
    uefa.set_defaults(func=cmd_seed_uefa)
    conmebol = sub.add_parser(
        "conmebol", help="add LIB/SUD/REC, their 2026 entrants, stubs and ranking")
    conmebol.add_argument("--season", type=int, default=2026)
    conmebol.add_argument("--bump-version", action="store_true")
    conmebol.set_defaults(func=cmd_seed_conmebol)
    afc = sub.add_parser(
        "afc", help="add ACL Elite/ACL Two, their 2026/27 field, authored clubs and order")
    afc.add_argument("--bump-version", action="store_true")
    afc.set_defaults(func=cmd_seed_afc)
    sa_cups = sub.add_parser(
        "sa-cups", help="add the Copa do Brasil, Supercopa Rei, Copa Argentina and Supercopa Argentina")
    sa_cups.add_argument("--season", type=int, default=2026)
    sa_cups.add_argument("--bump-version", action="store_true")
    sa_cups.set_defaults(func=cmd_seed_sa_cups)
    systems = sub.add_parser("systems", help="infer each manager's preferred shape from the source")
    systems.add_argument("--competition", default="all", choices=list(TOP_FLIGHTS) + ["all"])
    systems.add_argument("--bump-version", action="store_true")
    systems.set_defaults(func=cmd_systems)
    build = sub.add_parser("build", help="write data/pl_seed.sqlite from the snapshot")
    build.set_defaults(func=cmd_build)
    clean = sub.add_parser("clean", help="map blank nationalities to Stateless at data generation")
    clean.add_argument("--bump-version", action="store_true")
    clean.set_defaults(func=cmd_clean)
    verify = sub.add_parser("verify", help="check the shipped seed against the snapshot")
    verify.set_defaults(func=cmd_verify)
    ratings = sub.add_parser(
        "ratings",
        help="rebuild every card from the Sofifa-sourced sub-stat sheet",
    )
    ratings.add_argument("--sheet", default=str(RATINGS_SHEET))
    ratings.add_argument("--bump-version", action="store_true")
    ratings.set_defaults(func=cmd_ratings)
    backfill = sub.add_parser(
        "backfill-names",
        help="re-synthesize synthesized squads and backfill real full names",
    )
    backfill.add_argument("--sheet", default=str(RATINGS_SHEET))
    backfill.add_argument("--bump-version", action="store_true")
    backfill.add_argument("--build", action="store_true")
    backfill.set_defaults(func=cmd_backfill_names)
    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
