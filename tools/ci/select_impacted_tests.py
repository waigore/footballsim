#!/usr/bin/env python3
"""Select tier-1 suites from the dependency graph (#1529).

Rules:
- An edited `tests/test_*.gd` (or `.gd.uid`) runs that suite only.
- Non-graph files (`project.godot`, `gd-tools.toml`, `addons/**`, `tools/**`,
  `playtests/**`) use a small static rules table.
- Production `.gd` and `tests/support/*.gd` walk reverse graph edges outward,
  stopping at allowlisted hubs, and take the first depth with at least one
  suite. A 0-suite orphan with no hub, or more than 15 suites, fails closed.

`--check-complete` enforces the same rules across every non-hub file, so a PR
that creates a 16th test consumer fails immediately.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    import tomli as tomllib  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "ci"))
import dep_graph  # noqa: E402
import update_suite_durations  # noqa: E402

HUBS_PATH = ROOT / "tools" / "arch" / "arch_test_hubs.toml"
MAX_FILE_SUITES = 15
TIER1_MAX_SHARDS = 8
TIER1_TARGET_EXEC_SECONDS = 240.0
TIER1_WORKERS = 4
TIER1_ESTIMATED_OVERHEAD_SECONDS = 100.0

IN_SCOPE_PREFIXES = (
    "scenes/",
    "scripts/",
    "ui/",
    "autoload/",
    "tests/",
    "playtests/",
    "addons/",
)
IN_SCOPE_FILES = {
    "project.godot",
    "icon.png",
    "icon.svg",
    "gd-tools.toml",
    "tools/lint/lint_arch.py",
    "tools/arch/arch_test_hubs.toml",
    "tools/arch/arch_layer_debt.toml",
}
CI_PREFIX = "tools/ci/"

MISC_SUITES = ("tests/test_hud_chrome.gd",)
IMPACT_SUITES = ("tests/test_impact_map.gd",)
POISSON_SUITES = ("tests/test_poisson_model.gd",)

STATIC_FILES = {
    "tools/ci/suite_durations.json": IMPACT_SUITES,
    "project.godot": MISC_SUITES,
    "icon.png": MISC_SUITES,
    "icon.svg": MISC_SUITES,
    "gd-tools.toml": MISC_SUITES,
    "tools/lint/lint_arch.py": MISC_SUITES,
    "tools/arch/arch_layer_debt.toml": MISC_SUITES,
    "tools/arch/arch_test_hubs.toml": IMPACT_SUITES,
    "tests/check_poisson_agreement.gd": POISSON_SUITES,
    "tests/impact_map.toml": IMPACT_SUITES,
    "tests/check_poisson_agreement.gd.uid": POISSON_SUITES,
}
STATIC_PREFIXES = (
    ("addons/", MISC_SUITES),
    ("playtests/census/", POISSON_SUITES),
)


def load_hubs(path: Path = HUBS_PATH) -> dict[str, set[str]]:
    if not path.is_file():
        raise SystemExit(f"{path}: missing hub allowlist")
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    raw = data.get("hubs") or {}
    hubs: dict[str, set[str]] = {}
    for hub, names in raw.items():
        suites = {f"tests/{name}" for name in names}
        if len(suites) > MAX_FILE_SUITES:
            raise SystemExit(f"{path}: hub {hub} pins {len(suites)} suites (max {MAX_FILE_SUITES})")
        hubs[str(hub)] = suites
    return hubs


def suite_files() -> set[str]:
    return set(dep_graph.suite_files())


def in_scope(path: str) -> bool:
    if path in IN_SCOPE_FILES or path in STATIC_FILES:
        return True
    if path.startswith(CI_PREFIX) and path.endswith(".py"):
        return True
    return any(path.startswith(prefix) for prefix in IN_SCOPE_PREFIXES)


def _is_near_identical_rename(status: str, min_score: int = 90) -> bool:
    return (
        status.startswith("R")
        and status[1:].isdigit()
        and int(status[1:]) >= min_score
    )


def _git_diff_names(base_ref: str) -> list[str]:
    paths: set[str] = set()
    try:
        out = subprocess.check_output(
            ["git", "diff", "--name-status", "--diff-filter=ACMRD", f"{base_ref}...HEAD"],
            cwd=ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except subprocess.CalledProcessError:
        out = ""
    for line in out.splitlines():
        parts = line.strip().split("\t")
        if len(parts) < 2:
            continue
        if _is_near_identical_rename(parts[0]):
            continue
        paths.add(parts[-1])
    for cmd in (
        ["git", "diff", "--name-only", "--diff-filter=ACMRD", "HEAD"],
        ["git", "ls-files", "--others", "--exclude-standard"],
    ):
        try:
            out = subprocess.check_output(cmd, cwd=ROOT, text=True, stderr=subprocess.DEVNULL)
        except subprocess.CalledProcessError:
            continue
        for line in out.splitlines():
            line = line.strip()
            if line:
                paths.add(line)
    return sorted(paths)


def _static_suites(path: str) -> tuple[bool, set[str]]:
    if path in STATIC_FILES:
        return True, set(STATIC_FILES[path])
    if path.startswith(CI_PREFIX) and path.endswith(".py"):
        return True, set(IMPACT_SUITES)
    for prefix, suites in STATIC_PREFIXES:
        if path.startswith(prefix):
            return True, set(suites)
    return False, set()


def _suite_for(path: str) -> str | None:
    base = path[: -len(".uid")] if path.endswith(".gd.uid") else path
    if base.startswith("tests/test_") and base.endswith(".gd"):
        return base if (ROOT / base).is_file() else None
    return None


def _deleted_suite(path: str) -> bool:
    base = path[: -len(".uid")] if path.endswith(".gd.uid") else path
    return (
        base.startswith("tests/test_")
        and base.endswith(".gd")
        and not (ROOT / base).is_file()
    )


def resolve_path(
    path: str,
    graph: dict,
    hubs: dict[str, set[str]],
    suites: set[str],
) -> tuple[set[str], str | None]:
    """Return (suites, error) for one changed path."""
    suite = _suite_for(path)
    if suite is not None:
        return {suite}, None
    if _deleted_suite(path):
        return set(IMPACT_SUITES), None

    static, static_suites = _static_suites(path)
    if static:
        missing = sorted(s for s in static_suites if not (ROOT / s).is_file())
        if missing:
            return set(), f"static rule for {path} names a missing suite: {missing[0]}"
        return static_suites, None

    if path.endswith(".gd.uid"):
        path = path[: -len(".uid")]

    if path in hubs:
        return set(hubs[path]), None

    if (
        not (ROOT / path).is_file()
        and (path.endswith(".gd") or path.endswith(".tscn"))
    ):
        return set(IMPACT_SUITES), None

    if path.endswith(".gd") or path.endswith(".tscn"):
        if not path.startswith(("scripts/", "scenes/", "ui/", "autoload/", "tests/support/")):
            return set(), f"{path}: no selector rule"
        found, hit, depth = dep_graph.hub_stopped_bfs(
            graph["reverse"], path, suites, hubs
        )
        if depth is None:
            return set(), f"{path}: no suite reaches it and no hub guards it (untested code)"
        if not found:
            return set(), f"{path}: no suite reaches it and no hub guards it (untested code)"
        if len(found) > MAX_FILE_SUITES:
            hubs_label = ", ".join(sorted(hit)) if hit else "none"
            return set(), (
                f"{path}: selects {len(found)} suites (max {MAX_FILE_SUITES}); "
                f"split the module or shrink its fan-in (hub: {hubs_label})"
            )
        return found, None

    return set(), f"{path}: no selector rule"


def select(
    paths: list[str],
    graph: dict,
    hubs: dict[str, set[str]],
) -> tuple[list[str], list[str]]:
    """Return (sorted suite paths, errors)."""
    suites = suite_files()
    scoped = [path for path in paths if in_scope(path)]
    selected: set[str] = set()
    errors: list[str] = []
    for path in scoped:
        found, error = resolve_path(path, graph, hubs, suites)
        if error is not None:
            errors.append(error)
            continue
        selected.update(found)
    return sorted(selected), errors


def iter_production_gd() -> list[str]:
    files: list[str] = []
    for base in ("scripts", "scenes", "ui", "autoload"):
        root = ROOT / base
        if not root.is_dir():
            continue
        files.extend(
            path.relative_to(ROOT).as_posix() for path in sorted(root.rglob("*.gd"))
        )
    support = ROOT / "tests" / "support"
    if support.is_dir():
        files.extend(
            path.relative_to(ROOT).as_posix() for path in sorted(support.rglob("*.gd"))
        )
    return files


def check_hubs(hubs: dict[str, set[str]]) -> list[str]:
    errors: list[str] = []
    for hub, pinned in sorted(hubs.items()):
        if not (ROOT / hub).is_file():
            errors.append(f"{hub}: hub allowlist names a missing file")
        if len(pinned) > MAX_FILE_SUITES:
            errors.append(f"{hub}: hub pins {len(pinned)} suites (max {MAX_FILE_SUITES})")
        for suite in sorted(pinned):
            if not (ROOT / suite).is_file():
                errors.append(f"{hub}: hub pins a missing suite {suite}")
    return errors


def check_complete(graph: dict, hubs: dict[str, set[str]]) -> list[str]:
    errors = check_hubs(hubs)
    suites = suite_files()
    for path in iter_production_gd():
        if path in hubs:
            continue
        _found, error = resolve_path(path, graph, hubs, suites)
        if error is not None:
            errors.append(error)
    return errors


CAPTURED_RUNS = {
    "52050418222": (
        "tests/test_afc_access_constraints.gd", "tests/test_afc_entries.gd",
        "tests/test_afc_hub_ui.gd", "tests/test_austria_europe.gd",
        "tests/test_availability_constraints.gd",
        "tests/test_competition_projection_rollover.gd",
        "tests/test_continental_drops.gd", "tests/test_cup_season.gd",
        "tests/test_czech_cups.gd", "tests/test_denmark_cups.gd",
        "tests/test_denmark_europe.gd", "tests/test_denmark_seed.gd",
        "tests/test_greece_europe.gd", "tests/test_interest_constraints.gd",
        "tests/test_knockout_constraints.gd", "tests/test_league_cups.gd",
        "tests/test_league_europe.gd", "tests/test_league_europe_ui.gd",
        "tests/test_league_membership.gd", "tests/test_league_season.gd",
        "tests/test_league_sheets.gd", "tests/test_market_prize.gd",
        "tests/test_multi_league.gd", "tests/test_norway_cycle.gd",
        "tests/test_poland_europe.gd", "tests/test_pre_match.gd",
        "tests/test_scotland_europe_picks.gd", "tests/test_season_rollover_shapes.gd",
        "tests/test_sourced_cup_geometry.gd", "tests/test_squad_list.gd",
        "tests/test_switzerland_europe.gd", "tests/test_switzerland_ux.gd",
        "tests/test_turkey_europe.gd", "tests/test_uefa_coefficients.gd",
        "tests/test_uefa_live_access.gd", "tests/test_uefa_season.gd",
    ),
    "52053851691": (
        "tests/test_academy_promotion.gd", "tests/test_afc_projection.gd",
        "tests/test_afc_registration.gd", "tests/test_australia_cup.gd",
        "tests/test_australia_season.gd", "tests/test_australia_seed.gd",
        "tests/test_availability_constraints.gd", "tests/test_belgium_cups.gd",
        "tests/test_belgium_pyramid.gd", "tests/test_club_identity_continental.gd",
        "tests/test_club_identity_reads.gd",
        "tests/test_competition_projection_rollover.gd",
        "tests/test_cup_entrant_sources.gd", "tests/test_cup_pool_field.gd",
        "tests/test_cup_season.gd", "tests/test_czech_barrage.gd",
        "tests/test_czech_cups.gd", "tests/test_czech_lineup.gd",
        "tests/test_dutch_pyramid.gd", "tests/test_fixture_scheduler.gd",
        "tests/test_french_cups.gd", "tests/test_french_pyramid.gd",
        "tests/test_friendlies_ui.gd", "tests/test_greece_non_eu.gd",
        "tests/test_greece_registration_ui.gd", "tests/test_interest_constraints.gd",
        "tests/test_japan_cups.gd", "tests/test_jobs.gd", "tests/test_jobs_ui.gd",
        "tests/test_knockout_constraints.gd", "tests/test_korea_cup.gd",
        "tests/test_korea_market.gd", "tests/test_korea_pyramid.gd",
        "tests/test_league_cup_ui.gd", "tests/test_league_cups.gd",
        "tests/test_league_europe.gd", "tests/test_league_europe_ui.gd",
        "tests/test_lineup_constraints.gd", "tests/test_market_clearance.gd",
        "tests/test_market_deals.gd", "tests/test_market_prize.gd",
        "tests/test_market_registration.gd", "tests/test_market_sandbox.gd",
        "tests/test_market_ui.gd", "tests/test_market_windows.gd",
        "tests/test_match_engine_fuzz.gd", "tests/test_norway_ladder.gd",
        "tests/test_norway_rules.gd", "tests/test_poland_cups.gd",
        "tests/test_poland_pyramid.gd", "tests/test_portugal_cups.gd",
        "tests/test_portugal_pyramid.gd", "tests/test_pre_match.gd",
        "tests/test_repository_doors.gd", "tests/test_reserve_teams.gd",
        "tests/test_scotland_cup_refill.gd", "tests/test_scotland_pyramid.gd",
        "tests/test_season_geometry_constraints.gd", "tests/test_season_rollover.gd",
        "tests/test_season_rollover_cups.gd", "tests/test_switzerland_split.gd",
        "tests/test_turkey_cup_pools.gd", "tests/test_turkey_cup_ux.gd",
        "tests/test_turkey_pyramid.gd", "tests/test_turkey_registration.gd",
        "tests/test_turkey_ux.gd", "tests/test_wiki_season.gd",
        "tests/test_world_pulse.gd",
    ),
    "52059809309": (
        "tests/test_afc_hub_ui.gd", "tests/test_afc_projection.gd",
        "tests/test_australia_season.gd", "tests/test_austria_split.gd",
        "tests/test_austria_ux_labels.gd", "tests/test_belgium_pyramid.gd",
        "tests/test_club_identity_continental.gd", "tests/test_cup_season.gd",
        "tests/test_czech_barrage.gd", "tests/test_czech_split.gd",
        "tests/test_denmark_europe.gd", "tests/test_denmark_split.gd",
        "tests/test_denmark_ux.gd", "tests/test_dutch_pyramid.gd",
        "tests/test_english_pyramid.gd", "tests/test_form_guide.gd",
        "tests/test_greece_pyramid.gd", "tests/test_impact_map.gd",
        "tests/test_italian_pyramid.gd", "tests/test_japan_table_ux.gd",
        "tests/test_japan_ux.gd", "tests/test_korea_cup.gd",
        "tests/test_korea_geometry.gd", "tests/test_korea_podium_ux.gd",
        "tests/test_korea_pyramid.gd", "tests/test_korea_season.gd",
        "tests/test_korea_ux.gd", "tests/test_league_interest.gd",
        "tests/test_league_save.gd", "tests/test_league_season.gd",
        "tests/test_league_sheets.gd", "tests/test_league_surface.gd",
        "tests/test_league_ui_table.gd", "tests/test_market_prize.gd",
        "tests/test_multi_league.gd", "tests/test_portugal_pyramid.gd",
        "tests/test_projection_country_notes.gd", "tests/test_rules_split.gd",
        "tests/test_scotland_pyramid.gd", "tests/test_scotland_ux.gd",
        "tests/test_season_rollover.gd", "tests/test_spanish_pyramid.gd",
        "tests/test_sweden_ux.gd", "tests/test_switzerland_europe.gd",
        "tests/test_switzerland_split.gd", "tests/test_switzerland_ux.gd",
        "tests/test_turkey_ux.gd", "tests/test_ui_podium_body.gd",
        "tests/test_ui_state.gd", "tests/test_ui_table_board.gd",
    ),
    "52063625667": (
        "tests/test_academy_promotion.gd", "tests/test_afc_projection.gd",
        "tests/test_afc_registration.gd", "tests/test_australia_season.gd",
        "tests/test_australia_seed.gd", "tests/test_availability_constraints.gd",
        "tests/test_belgium_cups.gd", "tests/test_belgium_pyramid.gd",
        "tests/test_club_identity_market.gd",
        "tests/test_competition_projection_rollover.gd", "tests/test_cup_season.gd",
        "tests/test_custom_club_placement.gd", "tests/test_czech_barrage.gd",
        "tests/test_czech_lineup.gd", "tests/test_dutch_pyramid.gd",
        "tests/test_fixture_scheduler.gd", "tests/test_french_cups.gd",
        "tests/test_french_pyramid.gd", "tests/test_friendlies_ui.gd",
        "tests/test_greece_non_eu.gd", "tests/test_interest_constraints.gd",
        "tests/test_interest_long_press.gd", "tests/test_jobs.gd",
        "tests/test_jobs_ui.gd", "tests/test_knockout_constraints.gd",
        "tests/test_korea_market.gd", "tests/test_korea_podium_ux.gd",
        "tests/test_korea_pyramid.gd", "tests/test_league_cup_ui.gd",
        "tests/test_league_cups.gd", "tests/test_league_europe.gd",
        "tests/test_league_europe_ui.gd", "tests/test_league_interest_news.gd",
        "tests/test_league_place.gd", "tests/test_league_player_interest.gd",
        "tests/test_lineup_constraints.gd", "tests/test_managers.gd",
        "tests/test_market_deals.gd", "tests/test_market_loans.gd",
        "tests/test_market_prize.gd", "tests/test_marking_constraints.gd",
        "tests/test_match_engine_fuzz.gd", "tests/test_norway_ladder.gd",
        "tests/test_poland_pyramid.gd", "tests/test_portugal_cups.gd",
        "tests/test_portugal_pyramid.gd", "tests/test_pre_match.gd",
        "tests/test_repository_doors.gd", "tests/test_reserve_teams.gd",
        "tests/test_scotland_pyramid.gd", "tests/test_scotland_ux.gd",
        "tests/test_season_geometry_constraints.gd",
        "tests/test_season_rollover_cups.gd", "tests/test_spanish_lower.gd",
        "tests/test_sweden_rules.gd", "tests/test_sweden_ux.gd",
        "tests/test_switzerland_split.gd", "tests/test_switzerland_ux.gd",
        "tests/test_tactics.gd", "tests/test_turkey_pyramid.gd",
        "tests/test_turkey_registration.gd", "tests/test_ui_podium_body.gd",
        "tests/test_ui_wiki_player_interest.gd", "tests/test_wiki_screen.gd",
        "tests/test_world_pulse.gd",
    ),
    "52070957178": (
        "tests/test_academy_promotion.gd", "tests/test_afc_projection.gd",
        "tests/test_afc_registration.gd", "tests/test_australia_cup.gd",
        "tests/test_australia_season.gd", "tests/test_australia_seed.gd",
        "tests/test_availability_constraints.gd", "tests/test_belgium_cups.gd",
        "tests/test_belgium_pyramid.gd", "tests/test_club_identity_continental.gd",
        "tests/test_club_identity_reads.gd",
        "tests/test_competition_projection_rollover.gd",
        "tests/test_cup_entrant_sources.gd", "tests/test_cup_pool_field.gd",
        "tests/test_cup_season.gd", "tests/test_czech_barrage.gd",
        "tests/test_czech_cups.gd", "tests/test_czech_lineup.gd",
        "tests/test_dutch_pyramid.gd", "tests/test_fixture_scheduler.gd",
        "tests/test_french_cups.gd", "tests/test_french_pyramid.gd",
        "tests/test_friendlies_ui.gd", "tests/test_greece_non_eu.gd",
        "tests/test_interest_constraints.gd", "tests/test_japan_cups.gd",
        "tests/test_jobs.gd", "tests/test_jobs_ui.gd",
        "tests/test_knockout_constraints.gd", "tests/test_korea_cup.gd",
        "tests/test_korea_market.gd", "tests/test_korea_pyramid.gd",
        "tests/test_league_cup_ui.gd", "tests/test_league_cups.gd",
        "tests/test_league_europe.gd", "tests/test_league_europe_ui.gd",
        "tests/test_lineup_constraints.gd", "tests/test_market_prize.gd",
        "tests/test_match_engine_fuzz.gd", "tests/test_norway_ladder.gd",
        "tests/test_norway_rules.gd", "tests/test_poland_cups.gd",
        "tests/test_poland_pyramid.gd", "tests/test_portugal_cups.gd",
        "tests/test_portugal_pyramid.gd", "tests/test_pre_match.gd",
        "tests/test_repository_doors.gd", "tests/test_reserve_teams.gd",
        "tests/test_scotland_cup_refill.gd", "tests/test_scotland_pyramid.gd",
        "tests/test_season_geometry_constraints.gd",
        "tests/test_season_rollover_cups.gd", "tests/test_switzerland_split.gd",
        "tests/test_turkey_pyramid.gd", "tests/test_turkey_registration.gd",
        "tests/test_wiki_season.gd", "tests/test_world_pulse.gd",
    ),
}


def suite_seconds(suite: str, durations: dict[str, float], fallback: float) -> float:
    return float(durations.get(suite, fallback))


def simulate_shard_wall(
    suites: list[str],
    durations: dict[str, float],
    fallback: float,
    workers: int = TIER1_WORKERS,
) -> tuple[float, float]:
    loads = [0.0] * max(1, workers)
    total = 0.0
    for suite in sorted(suites):
        seconds = suite_seconds(suite, durations, fallback)
        total += seconds
        slot = min(range(len(loads)), key=lambda index: (loads[index], index))
        loads[slot] += seconds
    return (max(loads) if loads else 0.0), total


def pack_shards(
    suites: list[str],
    durations: dict[str, float],
    fallback: float,
    shards: int,
    workers: int = TIER1_WORKERS,
) -> list[list[str]]:
    if shards < 1:
        raise ValueError("shard count must be at least 1")
    packed: list[list[str]] = [[] for _ in range(shards)]
    order = sorted(
        suites,
        key=lambda suite: (-suite_seconds(suite, durations, fallback), suite),
    )
    for suite in order:
        best_key: tuple | None = None
        best_index = 0
        for index in range(shards):
            candidate = packed[index] + [suite]
            wall, worker_seconds = simulate_shard_wall(
                candidate, durations, fallback, workers
            )
            key = (wall, worker_seconds, len(candidate), index)
            if best_key is None or key < best_key:
                best_key = key
                best_index = index
        packed[best_index].append(suite)
    return [sorted(part) for part in packed]


def plan_shards(
    suites: list[str],
    durations: dict[str, float],
    fallback: float,
    max_shards: int = TIER1_MAX_SHARDS,
    target: float = TIER1_TARGET_EXEC_SECONDS,
    workers: int = TIER1_WORKERS,
) -> list[list[str]]:
    if not suites:
        return []
    unique = sorted(set(suites))
    limit = min(len(unique), max(1, max_shards))
    best_plan: list[list[str]] | None = None
    best_key: tuple[float, int] | None = None
    for shard_count in range(1, limit + 1):
        packed = pack_shards(unique, durations, fallback, shard_count, workers)
        max_wall = max(
            simulate_shard_wall(part, durations, fallback, workers)[0]
            for part in packed
        )
        if max_wall <= target:
            return packed
        key = (max_wall, shard_count)
        if best_key is None or key < best_key:
            best_key = key
            best_plan = packed
    return best_plan or [unique]


def self_test() -> int:
    failures: list[str] = []

    def graph(reverse: dict[str, set[str]]) -> dict:
        return {"reverse": reverse}

    suites = {"tests/test_a.gd", "tests/test_b.gd"}
    best, hit, depth = dep_graph.hub_stopped_bfs(
        graph({"scripts/sim/x.gd": {"tests/test_a.gd", "tests/test_b.gd"}})["reverse"],
        "scripts/sim/x.gd",
        suites,
        {},
    )
    if best != {"tests/test_a.gd", "tests/test_b.gd"} or hit or depth != 1:
        failures.append("a leaf must take its direct suites")
    hub = {"scripts/data/hub.gd": {"tests/test_a.gd"}}
    best, hit, depth = dep_graph.hub_stopped_bfs(
        graph({"scripts/data/internal.gd": {"scripts/data/hub.gd"}})["reverse"],
        "scripts/data/internal.gd",
        suites,
        hub,
    )
    if best != {"tests/test_a.gd"} or hit != {"scripts/data/hub.gd"}:
        failures.append("a hub internal must inherit the hub pin")
    best, _hit, depth = dep_graph.hub_stopped_bfs(
        graph({})["reverse"], "scripts/sim/orphan.gd", suites, {}
    )
    if best or depth is not None:
        failures.append("a 0-suite orphan without a hub must fail closed")
    static, found = _static_suites("project.godot")
    if not static or found != set(MISC_SUITES):
        failures.append("project.godot must use the static misc rule")
    # Alphabetical 4-worker dispatch simulator.
    alphabetical = {"tests/test_a.gd": 10.0, "tests/test_b.gd": 20.0,
                    "tests/test_c.gd": 30.0, "tests/test_d.gd": 40.0,
                    "tests/test_e.gd": 50.0}
    wall, total = simulate_shard_wall(sorted(alphabetical), alphabetical, 30.0)
    if wall != 60.0 or total != 150.0:
        failures.append(f"alphabetical simulator gave wall={wall} total={total}")
    unknown_wall, _unknown_total = simulate_shard_wall(
        ["tests/test_z.gd"], {}, 45.0
    )
    if unknown_wall != 45.0:
        failures.append(f"unknown suite must use fallback: {unknown_wall}")
    # Packing picks the fewest shards that meet 240s.
    ten = {f"tests/test_{i:02d}.gd": 100.0 for i in range(10)}
    packed = plan_shards(sorted(ten), ten, 30.0)
    if len(packed) != 2:
        failures.append(f"ten 100s suites should plan 2 shards, got {len(packed)}")
    for part in packed:
        if len(part) != 5:
            failures.append(f"packed shard sizes should be 5/5, got {part}")
    # A single outlier over 240s must not spawn extra shards.
    outlier = {"tests/test_big.gd": 300.0, "tests/test_a.gd": 10.0,
               "tests/test_b.gd": 10.0}
    outlier_plan = plan_shards(sorted(outlier), outlier, 30.0)
    if len(outlier_plan) != 1:
        failures.append(f"a single 300s outlier should stay 1 shard, got {outlier_plan}")
    # Longest-duration-first packing into the least-loaded 4-worker shard.
    varied = {"tests/test_a.gd": 80.0, "tests/test_b.gd": 70.0,
              "tests/test_c.gd": 60.0, "tests/test_d.gd": 30.0}
    packed_two = pack_shards(sorted(varied), varied, 30.0, 2)
    if packed_two != [["tests/test_a.gd"],
                      ["tests/test_b.gd", "tests/test_c.gd", "tests/test_d.gd"]]:
        failures.append(f"LPT packing mismatch: {packed_two}")
    flattened = [suite for part in packed_two for suite in part]
    if sorted(flattened) != sorted(varied) or len(flattened) != len(set(flattened)):
        failures.append(f"pack_shards must partition input disjointly: {packed_two}")
    durations, fallback = update_suite_durations.load_durations()
    for run_id, captured in sorted(CAPTURED_RUNS.items()):
        plan = plan_shards(list(captured), durations, fallback)
        if not plan or len(plan) > TIER1_MAX_SHARDS:
            failures.append(f"captured run {run_id} planned {len(plan)} shards")
            continue
        for index, part in enumerate(plan, start=1):
            wall, _total = simulate_shard_wall(part, durations, fallback)
            expected_total = wall + TIER1_ESTIMATED_OVERHEAD_SECONDS
            if wall > TIER1_TARGET_EXEC_SECONDS:
                failures.append(
                    f"run {run_id} shard {index} simulated test wall "
                    f"{wall:.1f}s over {TIER1_TARGET_EXEC_SECONDS:g}s"
                )
            if expected_total >= 480.0:
                failures.append(
                    f"run {run_id} shard {index} expected wall "
                    f"{expected_total:.1f}s is not well under 8 minutes"
                )
    if failures:
        print("impact selector self-test failed:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print(
        "impact selector self-test OK (BFS, hub inheritance, fail closed, "
        "static, duration-aware sharding)."
    )
    return 0


def write_github_output(suites: list[str], plan: list[list[str]]) -> None:
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if not gh_out:
        return
    shard_count = len(plan)
    shards_json = json.dumps(list(range(1, shard_count + 1)))
    with open(gh_out, "a", encoding="utf-8") as handle:
        handle.write("full=false\n")
        handle.write(f"shard_count={shard_count}\n")
        handle.write(f"shards={shards_json}\n")
        handle.write("suites<<EOF\n")
        for suite in suites:
            handle.write(f"{suite}\n")
        handle.write("EOF\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base",
        default="",
        help="Git ref for merge-base diff (default: origin/main or GITHUB_BASE_REF)",
    )
    parser.add_argument(
        "--check-complete",
        action="store_true",
        help="Fail if any non-hub file has 0 suites without a hub or more than 15",
    )
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--github-output", action="store_true")
    parser.add_argument("--print-command", action="store_true")
    parser.add_argument("--explain", action="store_true")
    parser.add_argument(
        "--shard",
        default="",
        help="Optional K/N duration-packed slice over the impacted suites",
    )
    parser.add_argument("paths", nargs="*", help="Optional explicit paths")
    args = parser.parse_args(argv)

    if args.self_test:
        return self_test()

    hubs = load_hubs()
    graph = dep_graph.build_graph()

    if args.check_complete:
        errors = check_complete(graph, hubs)
        if errors:
            print("Graph impact errors (strict):", file=sys.stderr)
            for line in errors:
                print(f"  {line}", file=sys.stderr)
            return 2
        print(
            f"graph impact complete ({len(iter_production_gd())} .gd files, "
            f"{len(hubs)} hubs)"
        )
        return 0

    base = args.base.strip()
    if not base:
        env_base = os.environ.get("GITHUB_BASE_REF", "").strip()
        base = f"origin/{env_base}" if env_base else "origin/main"

    paths = list(args.paths) if args.paths else _git_diff_names(base)
    suites, errors = select(paths, graph, hubs)
    if errors:
        print("Strict graph impact: selection failed:", file=sys.stderr)
        for line in errors:
            print(f"  {line}", file=sys.stderr)
        return 2
    try:
        durations, fallback = update_suite_durations.load_durations()
    except (OSError, ValueError) as error:
        print(f"Suite duration baseline failed to load: {error}", file=sys.stderr)
        return 2

    if args.github_output:
        plan = plan_shards(suites, durations, fallback)
        write_github_output(suites, plan)
        out_dir = ROOT / ".gd-tools"
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "impact-suites.txt").write_text(
            "".join(f"{s}\n" for s in suites), encoding="utf-8"
        )

    if args.shard:
        parts = args.shard.split("/")
        if len(parts) != 2 or not all(p.isdigit() for p in parts):
            print(f"Invalid --shard {args.shard!r}; expected K/N.", file=sys.stderr)
            return 2
        shard_index, shard_total = int(parts[0]), int(parts[1])
        try:
            if shard_total < 1 or shard_index < 1 or shard_index > shard_total:
                raise ValueError(f"invalid shard {shard_index}/{shard_total}")
            if suites:
                suites = pack_shards(
                    suites, durations, fallback, shard_total
                )[shard_index - 1]
        except ValueError as error:
            print(f"Invalid --shard {args.shard!r}: {error}", file=sys.stderr)
            return 2

    if not suites:
        print("NONE")
        return 0

    for suite in suites:
        print(suite)
    if args.print_command:
        joined = " ".join(suites)
        print(
            f"gd-tools test --coverage --parallel 4 --timeout 240 "
            f"--durations 10 {joined}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
