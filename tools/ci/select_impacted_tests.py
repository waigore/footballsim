#!/usr/bin/env python3
"""Select tier-1 suites from the dependency graph (#1529).

Rules:
- An edited `tests/test_*.gd` runs that suite only.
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
from bisect import insort
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    import tomli as tomllib  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "ci"))
import dep_graph  # noqa: E402

HUBS_PATH = ROOT / "tools" / "arch" / "arch_test_hubs.toml"
SUITE_DURATIONS_PATH = ROOT / "tools" / "ci" / "suite_durations.json"
MAX_FILE_SUITES = 15
TIER1_MAX_SHARDS = 8
TIER2_SHARD_COUNT = 12
MAX_SHARD_COUNT = max(TIER1_MAX_SHARDS, TIER2_SHARD_COUNT)
TIER1_TARGET_EXEC_SECONDS = 240
TIER1_SUITE_MAX_SECONDS = 150
TIER1_WORKERS = 4
TIER1_STATEFUL_WORKERS = 2
TIER1_SETUP_SECONDS = 100
MIN_FALLBACK_SECONDS = 30
HEAVY_DB_THRESHOLD_SECONDS = 30.0
DEFERRED_FILES_PATH = ROOT / ".gd-tools" / "deferred-files.txt"
DB_ROOTS = frozenset({
    "scripts/data/pl_db.gd",
    "scripts/data/league_save.gd",
    "scripts/data/pl_repository.gd",
    "tests/support/season_mint.gd",
    "tests/support/market_sandbox.gd",
    "tests/support/scratch.gd",
})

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
    "tools/ci/suite_durations.json",
}
CI_PREFIX = "tools/ci/"

MISC_SUITES = ("tests/test_hud_chrome.gd",)
IMPACT_SUITES = ("tests/test_impact_map.gd",)
POISSON_SUITES = ("tests/test_poisson_model.gd",)

STATIC_FILES = {
    "project.godot": MISC_SUITES,
    "icon.png": MISC_SUITES,
    "icon.svg": MISC_SUITES,
    "gd-tools.toml": MISC_SUITES,
    "tools/lint/lint_arch.py": MISC_SUITES,
    "tools/arch/arch_layer_debt.toml": MISC_SUITES,
    "tools/arch/arch_test_hubs.toml": IMPACT_SUITES,
    "tools/ci/suite_durations.json": IMPACT_SUITES,
    "tests/check_poisson_agreement.gd": POISSON_SUITES,
    "tests/impact_map.toml": IMPACT_SUITES,
    "ui/themes/footballsim.tres": (
        "tests/test_ui_theme.gd",
        "tests/test_ui_typography.gd",
    ),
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
    if path.endswith(".uid") and not path.startswith("addons/"):
        return False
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
    if path.startswith("tests/test_") and path.endswith(".gd"):
        return path if (ROOT / path).is_file() else None
    return None


def _deleted_suite(path: str) -> bool:
    return (
        path.startswith("tests/test_")
        and path.endswith(".gd")
        and not (ROOT / path).is_file()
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
        return found, None

    return set(), f"{path}: no selector rule"


def is_db_using_suite(suite: str, graph: dict) -> bool:
    fwd = graph.get("forward") or {}
    seen: set[str] = set()
    stack = [suite]
    while stack:
        cur = stack.pop()
        if cur in seen:
            continue
        seen.add(cur)
        if cur in DB_ROOTS or (cur != suite and cur.startswith("scripts/data/")):
            return True
        if cur.startswith("scripts/sim/league/league_season"):
            return True
        for nxt in fwd.get(cur, ()):
            if nxt not in seen:
                stack.append(nxt)
    return False


def is_heavy_db_suite(
    suite: str,
    graph: dict,
    durations: dict[str, float],
    fallback: float,
    threshold: float = HEAVY_DB_THRESHOLD_SECONDS,
) -> bool:
    if duration_for(suite, durations, fallback) < threshold:
        return False
    return is_db_using_suite(suite, graph)


def select_with_deferrals(
    paths: list[str],
    graph: dict,
    hubs: dict[str, set[str]],
    durations: dict[str, float] | None = None,
    fallback: float = MIN_FALLBACK_SECONDS,
    defer_heavy_db: bool = True,
) -> tuple[list[str], list[str], list[str]]:
    """Return `(tier1_suites, errors, deferred_production_files)`."""
    suites = suite_files()
    if durations is None and defer_heavy_db:
        durations, fallback = load_suite_durations()
    dur_map = durations or {}
    scoped = [path for path in paths if in_scope(path)]
    directly_edited = {s for p in scoped if (s := _suite_for(p)) is not None}
    selected: set[str] = set()
    errors: list[str] = []
    deferred_files: set[str] = set()
    saw_deferred = False

    for path in scoped:
        found, error = resolve_path(path, graph, hubs, suites)
        if error is not None:
            errors.append(error)
            continue
        if not defer_heavy_db or _suite_for(path) is not None:
            selected.update(found)
            continue
        kept = {
            s for s in found
            if s in directly_edited or not is_heavy_db_suite(s, graph, dur_map, fallback)
        }
        dropped = found - kept
        if dropped:
            saw_deferred = True
        if kept:
            selected.update(kept)
        elif dropped and path.endswith(".gd") and path.startswith(("scripts/", "scenes/", "ui/", "autoload/")):
            deferred_files.add(path)

    if not selected and saw_deferred and not errors:
        selected.update(MISC_SUITES)
    return sorted(selected), errors, sorted(deferred_files)


def select(
    paths: list[str],
    graph: dict,
    hubs: dict[str, set[str]],
) -> tuple[list[str], list[str]]:
    """Return (sorted suite paths, errors)."""
    selected, errors, _deferred = select_with_deferrals(
        paths, graph, hubs, defer_heavy_db=False
    )
    return selected, errors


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


def load_suite_durations(
    path: Path = SUITE_DURATIONS_PATH,
) -> tuple[dict[str, float], float]:
    if not path.is_file():
        raise SystemExit(f"{path}: missing suite duration baseline")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SystemExit(f"{path}: unreadable suite durations ({error})")
    if not isinstance(data, dict):
        raise SystemExit(f"{path}: expected a JSON object")
    raw = data.get("suites")
    fallback_raw = data.get("fallback_seconds")
    if not isinstance(raw, dict) or not raw:
        raise SystemExit(f"{path}: suites must be a non-empty object")
    if (
        isinstance(fallback_raw, bool)
        or not isinstance(fallback_raw, (int, float))
        or fallback_raw < MIN_FALLBACK_SECONDS
    ):
        raise SystemExit(
            f"{path}: fallback_seconds must be a number >= {MIN_FALLBACK_SECONDS}"
        )
    durations: dict[str, float] = {}
    for suite, seconds in raw.items():
        if (
            isinstance(seconds, bool)
            or not isinstance(seconds, (int, float))
            or seconds <= 0
        ):
            raise SystemExit(f"{path}: {suite}: duration must be a positive number")
        durations[str(suite)] = float(seconds)
    return durations, float(fallback_raw)


def duration_for(suite: str, durations: dict[str, float], fallback: float) -> float:
    return durations.get(suite, fallback)


def stateful_suites(suites: list[str], graph: dict) -> set[str]:
    """Suites the batched runner isolates as stateful, run at `--parallel-db`."""
    try:
        import run_batched_tests
    except ImportError:
        return set()
    forward = graph.get("forward", {})
    return {
        suite for suite in suites
        if run_batched_tests.is_stateful_suite(suite, forward)
    }


def _pool_wall(ordered: list[str], dmap: dict[str, float], workers: int) -> float:
    if not ordered or workers <= 0:
        return 0.0
    loads = [0.0] * workers
    for suite in ordered:
        slot = min(range(workers), key=lambda index: (loads[index], index))
        loads[slot] += dmap[suite]
    return max(loads)


def _wall_for_order(
    ordered: list[str],
    dmap: dict[str, float],
    workers: int = TIER1_WORKERS,
    stateful: set[str] | frozenset[str] = frozenset(),
    stateful_workers: int = TIER1_STATEFUL_WORKERS,
) -> float:
    if not ordered:
        return 0.0
    if not stateful or stateful_workers >= workers:
        return _pool_wall(ordered, dmap, workers)
    pure = [suite for suite in ordered if suite not in stateful]
    isolated = [suite for suite in ordered if suite in stateful]
    return _pool_wall(pure, dmap, workers) + _pool_wall(isolated, dmap, stateful_workers)


def simulated_wall(
    suites: list[str],
    durations: dict[str, float],
    fallback: float,
    workers: int = TIER1_WORKERS,
    overhead: float = 0.0,
    stateful: set[str] | frozenset[str] = frozenset(),
    stateful_workers: int = TIER1_STATEFUL_WORKERS,
) -> float:
    """Simulate the batched runner: pure pool at 4 workers, stateful at 2."""
    dmap = {
        suite: duration_for(suite, durations, fallback) + overhead
        for suite in suites
    }
    return _wall_for_order(sorted(suites), dmap, workers, stateful, stateful_workers)


def pack_suites(
    suites: list[str],
    shard_count: int,
    durations: dict[str, float],
    fallback: float,
    workers: int = TIER1_WORKERS,
    overhead: float = 0.0,
    stateful: set[str] | frozenset[str] = frozenset(),
    stateful_workers: int = TIER1_STATEFUL_WORKERS,
) -> list[list[str]]:
    if shard_count < 1:
        raise ValueError(f"invalid shard count {shard_count}")
    dmap = {
        suite: duration_for(suite, durations, fallback) + overhead
        for suite in suites
    }
    order = sorted(suites, key=lambda suite: (-dmap[suite], suite))
    buckets: list[list[str]] = [[] for _ in range(shard_count)]
    for suite in order:
        best_key: tuple[float, float, int, int] | None = None
        best_index = 0
        for index in range(shard_count):
            trial = list(buckets[index])
            insort(trial, suite)
            wall = _wall_for_order(trial, dmap, workers, stateful, stateful_workers)
            worker_seconds = sum(dmap[item] for item in trial)
            key = (round(wall, 6), round(worker_seconds, 6), len(trial), index)
            if best_key is None or key < best_key:
                best_key = key
                best_index = index
        insort(buckets[best_index], suite)
    return buckets


def plan_shards(
    suites: list[str],
    durations: dict[str, float],
    fallback: float,
    target: float = TIER1_TARGET_EXEC_SECONDS,
    max_shards: int = TIER1_MAX_SHARDS,
    workers: int = TIER1_WORKERS,
    overhead: float = 0.0,
    stateful: set[str] | frozenset[str] = frozenset(),
    stateful_workers: int = TIER1_STATEFUL_WORKERS,
) -> dict:
    if not suites:
        return {
            "shard_count": 0,
            "shards": [],
            "max_test_wall": 0.0,
            "target_met": True,
        }
    upper = min(len(suites), max_shards)
    best: dict | None = None
    for count in range(1, upper + 1):
        shards = pack_suites(suites, count, durations, fallback, workers, overhead,
            stateful, stateful_workers)
        wall = max(
            simulated_wall(part, durations, fallback, workers, overhead,
                stateful, stateful_workers)
            for part in shards
        )
        candidate = {
            "shard_count": count,
            "shards": shards,
            "max_test_wall": wall,
            "target_met": wall <= target + 1e-6,
        }
        if candidate["target_met"]:
            return candidate
        if best is None or (wall, count) < (best["max_test_wall"], best["shard_count"]):
            best = candidate
    assert best is not None
    return best


CAPTURED_TIER1_RUNS = {
    "52050418222": (
        "tests/test_afc_access_constraints.gd", "tests/test_afc_entries.gd",
        "tests/test_afc_hub_ui.gd", "tests/test_austria_europe.gd",
        "tests/test_availability_constraints.gd", "tests/test_competition_projection_rollover.gd",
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
        "tests/test_club_identity_reads.gd", "tests/test_competition_projection_rollover.gd",
        "tests/test_cup_entrant_sources.gd", "tests/test_cup_pool_field.gd",
        "tests/test_cup_season.gd", "tests/test_czech_barrage.gd",
        "tests/test_czech_cups.gd", "tests/test_czech_lineup.gd",
        "tests/test_dutch_pyramid.gd", "tests/test_fixture_scheduler.gd",
        "tests/test_french_cups.gd", "tests/test_french_pyramid.gd",
        "tests/test_friendlies_ui.gd", "tests/test_greece_non_eu.gd",
        "tests/test_greece_registration_ui.gd", "tests/test_interest_constraints.gd",
        "tests/test_japan_cups.gd", "tests/test_jobs.gd",
        "tests/test_jobs_ui.gd", "tests/test_knockout_constraints.gd",
        "tests/test_korea_cup.gd", "tests/test_korea_market.gd",
        "tests/test_korea_pyramid.gd", "tests/test_league_cup_ui.gd",
        "tests/test_league_cups.gd", "tests/test_league_europe.gd",
        "tests/test_league_europe_ui.gd", "tests/test_lineup_constraints.gd",
        "tests/test_market_clearance.gd", "tests/test_market_deals.gd",
        "tests/test_market_prize.gd", "tests/test_market_registration.gd",
        "tests/test_market_sandbox.gd", "tests/test_market_ui.gd",
        "tests/test_market_windows.gd", "tests/test_match_engine_fuzz.gd",
        "tests/test_norway_ladder.gd", "tests/test_norway_rules.gd",
        "tests/test_poland_cups.gd", "tests/test_poland_pyramid.gd",
        "tests/test_portugal_cups.gd", "tests/test_portugal_pyramid.gd",
        "tests/test_pre_match.gd", "tests/test_repository_doors.gd",
        "tests/test_reserve_teams.gd", "tests/test_scotland_cup_refill.gd",
        "tests/test_scotland_pyramid.gd", "tests/test_season_geometry_constraints.gd",
        "tests/test_season_rollover.gd", "tests/test_season_rollover_cups.gd",
        "tests/test_switzerland_split.gd", "tests/test_turkey_cup_pools.gd",
        "tests/test_turkey_cup_ux.gd", "tests/test_turkey_pyramid.gd",
        "tests/test_turkey_registration.gd", "tests/test_turkey_ux.gd",
        "tests/test_wiki_season.gd", "tests/test_world_pulse.gd",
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
        "tests/test_club_identity_market.gd", "tests/test_competition_projection_rollover.gd",
        "tests/test_cup_season.gd", "tests/test_custom_club_placement.gd",
        "tests/test_czech_barrage.gd", "tests/test_czech_lineup.gd",
        "tests/test_dutch_pyramid.gd", "tests/test_fixture_scheduler.gd",
        "tests/test_french_cups.gd", "tests/test_french_pyramid.gd",
        "tests/test_friendlies_ui.gd", "tests/test_greece_non_eu.gd",
        "tests/test_interest_constraints.gd", "tests/test_interest_long_press.gd",
        "tests/test_jobs.gd", "tests/test_jobs_ui.gd",
        "tests/test_knockout_constraints.gd", "tests/test_korea_market.gd",
        "tests/test_korea_podium_ux.gd", "tests/test_korea_pyramid.gd",
        "tests/test_league_cup_ui.gd", "tests/test_league_cups.gd",
        "tests/test_league_europe.gd", "tests/test_league_europe_ui.gd",
        "tests/test_league_interest_news.gd", "tests/test_league_place.gd",
        "tests/test_league_player_interest.gd", "tests/test_lineup_constraints.gd",
        "tests/test_managers.gd", "tests/test_market_deals.gd",
        "tests/test_market_loans.gd", "tests/test_market_prize.gd",
        "tests/test_marking_constraints.gd", "tests/test_match_engine_fuzz.gd",
        "tests/test_norway_ladder.gd", "tests/test_poland_pyramid.gd",
        "tests/test_portugal_cups.gd", "tests/test_portugal_pyramid.gd",
        "tests/test_pre_match.gd", "tests/test_repository_doors.gd",
        "tests/test_reserve_teams.gd", "tests/test_scotland_pyramid.gd",
        "tests/test_scotland_ux.gd", "tests/test_season_geometry_constraints.gd",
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
        "tests/test_club_identity_reads.gd", "tests/test_competition_projection_rollover.gd",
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
        "tests/test_season_geometry_constraints.gd", "tests/test_season_rollover_cups.gd",
        "tests/test_switzerland_split.gd", "tests/test_turkey_pyramid.gd",
        "tests/test_turkey_registration.gd", "tests/test_wiki_season.gd",
        "tests/test_world_pulse.gd",
    ),
}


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
    uid_out_of_scope = ("scripts/sim/x.gd.uid", "tests/test_a.gd.uid", "scenes/main.gd.uid")
    if any(in_scope(path) for path in uid_out_of_scope):
        failures.append("non-addon .uid paths must be out of scope")
    if not in_scope("addons/gd-tools-test/gd_tools_test.gd.uid"):
        failures.append("an addons/ .uid path must stay in scope")
    if select(list(uid_out_of_scope), graph({}), {}) != ([], []):
        failures.append("non-addon .uid paths must select no suites and no errors")
    addon_suites, addon_errors = select(
        ["addons/gd-tools-test/gd_tools_test.gd.uid"], graph({}), {}
    )
    if addon_suites != sorted(MISC_SUITES) or addon_errors:
        failures.append(
            f"an addons/ .uid path must map to MISC_SUITES: {addon_suites} {addon_errors}"
        )
    heavy_graph = {
        "forward": {
            "tests/test_heavy.gd": {"scripts/data/pl_db.gd"},
            "tests/test_fast.gd": set(),
        },
        "reverse": {
            "scripts/sim/heavy_only.gd": {"tests/test_heavy.gd"},
            "scripts/sim/mixed.gd": {"tests/test_heavy.gd", "tests/test_fast.gd"},
        },
    }
    heavy_durs = {"tests/test_heavy.gd": 45.0, "tests/test_fast.gd": 2.0}
    if not is_heavy_db_suite("tests/test_heavy.gd", heavy_graph, heavy_durs, 30.0):
        failures.append("a >=30s DB suite must classify as heavy_db")
    if is_heavy_db_suite("tests/test_fast.gd", heavy_graph, heavy_durs, 30.0):
        failures.append("a fast pure suite must not classify as heavy_db")
    if is_heavy_db_suite("tests/test_heavy.gd", heavy_graph, {"tests/test_heavy.gd": 10.0}, 30.0):
        failures.append("a <30s DB suite must not classify as heavy_db")

    equal_100 = {name: 100.0 for name in ("a", "b", "c", "d", "e")}
    if simulated_wall(list(equal_100), equal_100, 30.0) != 200.0:
        failures.append("five 100s suites on four workers must simulate a 200s wall")
    late_heavy = {"a": 1.0, "b": 1.0, "c": 1.0, "d": 100.0, "e": 100.0}
    if simulated_wall(list(late_heavy), late_heavy, 30.0) != 101.0:
        failures.append("alphabetical dispatch must start the last heavy suite at t=1")
    if simulated_wall(["unknown", "other"], {}, 42.0) != 42.0:
        failures.append("unknown suites must use the fallback duration")
    tie = pack_suites(["b", "a"], 2, {"a": 10.0, "b": 10.0}, 30.0)
    if tie != [["a"], ["b"]]:
        failures.append(f"equal-duration packing tie-break mismatch: {tie}")
    db_graph = {"forward": {
        suite: {"scripts/data/pl_db.gd"} for suite in ("d1.gd", "d2.gd")
    }}
    pure_names = ["p1.gd", "p2.gd"]
    classified = stateful_suites(["d1.gd", "d2.gd"] + pure_names, db_graph)
    if classified != {"d1.gd", "d2.gd"}:
        failures.append(f"stateful classification mismatch: {sorted(classified)}")
    db_durs = {"d1.gd": 100.0, "d2.gd": 100.0}
    if simulated_wall(["d1.gd", "d2.gd"], db_durs, 30.0, stateful=classified) != 100.0:
        failures.append("two stateful suites at parallel-db 2 must simulate a 100s wall")
    if simulated_wall(["d1.gd", "d2.gd"] + pure_names, db_durs, 30.0,
            stateful=classified) != 130.0:
        failures.append("pure and stateful pools must run one after the other")
    wide_db = {f"tests/test_db_{index:02d}.gd": 100.0 for index in range(10)}
    db_plan = plan_shards(list(wide_db), wide_db, 30.0, stateful=set(wide_db))
    if db_plan["shard_count"] < 2 or not db_plan["target_met"]:
        failures.append(
            "ten 100s stateful suites must split for parallel-db 2: "
            f"{db_plan['shard_count']} {db_plan['max_test_wall']:.1f}"
        )
    packed = pack_suites(["z", "y", "x"], 2, {"x": 10.0, "y": 5.0, "z": 4.0}, 30.0)
    if sorted(item for part in packed for item in part) != ["x", "y", "z"]:
        failures.append(f"packing must partition suites disjointly: {packed}")
    flat_small = plan_shards(["a", "b", "c"], {"a": 30.0, "b": 40.0, "c": 50.0}, 30.0)
    if flat_small["shard_count"] != 1:
        failures.append("a single 240s-or-less wall must stay inline as one shard")
    heavy = {f"s{i:02d}.gd": 100.0 for i in range(12)}
    spread = plan_shards(list(heavy), heavy, 30.0)
    if spread["shard_count"] != 2 or spread["max_test_wall"] > 240.0 + 1e-6:
        failures.append(f"twelve 100s suites must pack into two shards: {spread['max_test_wall']}")
    first_outlier = {"a": 400.0, "b": 10.0, "c": 10.0, "d": 10.0, "e": 10.0}
    if plan_shards(list(first_outlier), first_outlier, 30.0)["shard_count"] != 1:
        failures.append("an early outlier that already fits 4 workers must not add shards")
    late_outlier = {"a": 10.0, "b": 10.0, "c": 10.0, "d": 10.0, "e": 400.0}
    late_plan = plan_shards(list(late_outlier), late_outlier, 30.0)
    if late_plan["shard_count"] != 2 or late_plan["max_test_wall"] != 400.0:
        failures.append("a late outlier must isolate to the fewest shards hitting its wall")
    mixed = {"h": 60.0, "l1": 1.0, "l2": 1.0, "l3": 1.0, "l4": 1.0, "l5": 1.0}
    flat_counts = sorted(len(part) for part in pack_suites(list(mixed), 2, mixed, 30.0))
    over_counts = sorted(
        len(part) for part in pack_suites(list(mixed), 2, mixed, 30.0, overhead=60.0)
    )
    if flat_counts != [1, 5] or over_counts != [2, 4]:
        failures.append(
            f"per-suite overhead must balance suite counts: {flat_counts} {over_counts}"
        )
    if sorted(item for part in pack_suites(list(mixed), 2, mixed, 30.0, overhead=60.0)
              for item in part) != sorted(mixed):
        failures.append("overhead packing must partition suites disjointly")

    try:
        durations, fallback = load_suite_durations()
    except SystemExit as error:
        failures.append(f"checked-in suite durations failed to load ({error})")
        durations, fallback = {}, float(MIN_FALLBACK_SECONDS)
    over = sorted(
        suite
        for suite, seconds in durations.items()
        if seconds > TIER1_SUITE_MAX_SECONDS
    )
    if over:
        failures.append(
            f"{len(over)} suite(s) exceed {TIER1_SUITE_MAX_SECONDS}s: {over[:3]}"
        )
    if fallback < MIN_FALLBACK_SECONDS:
        failures.append(f"fallback {fallback:g}s is below {MIN_FALLBACK_SECONDS}s")
    full = sorted(suite_files())
    full_parts = pack_suites(full, TIER2_SHARD_COUNT, durations, fallback, overhead=60.0)
    if sorted(item for part in full_parts for item in part) != full:
        failures.append("tier-2 full-suite shard packing must cover every suite once")
    if len(full_parts) != TIER2_SHARD_COUNT or any(not part for part in full_parts):
        failures.append("tier-2 full-suite shard packing must fill every shard")
    many = {f"tests/test_tiny_{index:02d}.gd": 5.0 for index in range(28)}
    many_plan = plan_shards(list(many), many, 30.0, overhead=60.0)
    if many_plan["shard_count"] != 3 or not many_plan["target_met"]:
        failures.append(
            "per-suite overhead must split 28 five-second suites into 3 shards: "
            f"{many_plan['shard_count']} {many_plan['max_test_wall']:.1f}"
        )
    replay_max = 0.0
    for run, captured in sorted(CAPTURED_TIER1_RUNS.items()):
        plan = plan_shards(list(captured), durations, fallback, overhead=60.0)
        projected = plan["max_test_wall"] + TIER1_SETUP_SECONDS
        replay_max = max(replay_max, plan["max_test_wall"])
        if not plan["target_met"]:
            failures.append(
                f"captured run {run}: max shard test wall {plan['max_test_wall']:.1f}s "
                f"exceeds {TIER1_TARGET_EXEC_SECONDS}s"
            )
        if projected >= 8 * 60:
            failures.append(
                f"captured run {run}: projected wall {projected:.1f}s hits the 8-minute limit"
            )
        if any(not part for part in plan["shards"]):
            failures.append(f"captured run {run}: packing left an empty shard")
    if failures:
        print("impact selector self-test failed:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print(
        "impact selector self-test OK (BFS, hub inheritance, fail closed, static, "
        f"duration sharding; 5 captured runs max wall {replay_max:.1f}s)."
    )
    return 0


def write_github_output(
    suites: list[str],
    overhead: float = 0.0,
    stateful: set[str] | frozenset[str] = frozenset(),
) -> None:
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if not gh_out:
        return
    durations, fallback = load_suite_durations()
    plan = plan_shards(suites, durations, fallback, overhead=overhead, stateful=stateful)
    shard_count = plan["shard_count"]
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
        "--all-suites",
        action="store_true",
        help="Plan every discovered suite (tier-2 full suite), ignoring the diff",
    )
    parser.add_argument(
        "--shard",
        default="",
        help="Optional K/N duration-packed slice over the selected suites",
    )
    parser.add_argument(
        "--shard-overhead",
        type=float,
        default=0.0,
        help="Per-suite startup seconds folded into --shard packing",
    )
    parser.add_argument(
        "--no-defer-heavy-db",
        action="store_true",
        help="Do not defer >=30s DB-using suites to Tier 2/3",
    )
    parser.add_argument(
        "--write-deferred",
        default="",
        help="Write deferred production .gd paths (one per line) to this file",
    )
    parser.add_argument("paths", nargs="*", help="Optional explicit paths")
    args = parser.parse_args(argv)

    if args.self_test:
        return self_test()

    if args.shard_overhead < 0.0:
        print("--shard-overhead must be non-negative", file=sys.stderr)
        return 2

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

    deferred_files: list[str] = []
    if args.all_suites:
        suites, errors = sorted(suite_files()), []
    else:
        paths = list(args.paths) if args.paths else _git_diff_names(base)
        suites, errors, deferred_files = select_with_deferrals(
            paths,
            graph,
            hubs,
            defer_heavy_db=not args.no_defer_heavy_db,
        )
    if errors:
        print("Strict graph impact: selection failed:", file=sys.stderr)
        for line in errors:
            print(f"  {line}", file=sys.stderr)
        return 2

    stateful = stateful_suites(suites, graph)

    deferred_out = Path(args.write_deferred) if args.write_deferred else (
        DEFERRED_FILES_PATH if args.github_output else None
    )
    if deferred_out is not None:
        deferred_out.parent.mkdir(parents=True, exist_ok=True)
        deferred_out.write_text(
            "".join(f"{p}\n" for p in deferred_files), encoding="utf-8"
        )

    if args.shard:
        parts = args.shard.split("/")
        if len(parts) != 2 or not all(p.isdigit() for p in parts):
            print(f"Invalid --shard {args.shard!r}; expected K/N.", file=sys.stderr)
            return 2
        shard_index, shard_total = int(parts[0]), int(parts[1])
        if shard_total < 1 or shard_total > MAX_SHARD_COUNT:
            print(
                f"Invalid --shard {args.shard!r}: total must be 1..{MAX_SHARD_COUNT}",
                file=sys.stderr,
            )
            return 2
        if shard_index < 1 or shard_index > shard_total:
            print(
                f"Invalid --shard {args.shard!r}: index must be 1..{shard_total}",
                file=sys.stderr,
            )
            return 2
        durations, fallback = load_suite_durations()
        packed = pack_suites(
            suites, shard_total, durations, fallback, overhead=args.shard_overhead,
            stateful=stateful,
        )
        suites = packed[shard_index - 1]

    if args.github_output:
        write_github_output(suites, args.shard_overhead, stateful)
        out_dir = ROOT / ".gd-tools"
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "impact-suites.txt").write_text(
            "".join(f"{s}\n" for s in suites), encoding="utf-8"
        )

    if not suites:
        print("NONE")
        return 0

    for suite in suites:
        print(suite)
    if args.print_command:
        joined = " ".join(suites)
        print(f"gd-tools test --coverage --parallel 4 --timeout 240 {joined}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
