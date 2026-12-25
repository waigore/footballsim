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

HUBS_PATH = ROOT / "tools" / "arch" / "arch_test_hubs.toml"
MAX_FILE_SUITES = 15
TIER1_MAX_PER_SHARD = 9
TIER1_MAX_SHARDS = 6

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


def plan_shard_count(
    suite_count: int,
    max_per_shard: int = TIER1_MAX_PER_SHARD,
    max_shards: int = TIER1_MAX_SHARDS,
) -> int:
    if suite_count <= 0:
        return 0
    return min(max_shards, max(1, (suite_count + max_per_shard - 1) // max_per_shard))


def slice_shard(suites: list[str], index: int, total: int) -> list[str]:
    if total < 1 or index < 1 or index > total:
        raise ValueError(f"invalid shard {index}/{total}")
    return suites[index - 1 :: total]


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
    expected_counts = {
        0: 0,
        1: 1,
        9: 1,
        10: 2,
        18: 2,
        19: 3,
        27: 3,
        28: 4,
        36: 4,
        37: 5,
        45: 5,
        46: 6,
        80: 6,
    }
    for count, expected in expected_counts.items():
        got = plan_shard_count(count)
        if got != expected:
            failures.append(f"plan_shard_count({count}) gave {got}, expected {expected}")
    sample = ["a", "b", "c", "d", "e"]
    slices = [slice_shard(sample, idx, 3) for idx in (1, 2, 3)]
    if slices != [["a", "d"], ["b", "e"], ["c"]]:
        failures.append(f"slice_shard round-robin mismatch: {slices}")
    flattened = [item for part in slices for item in part]
    if len(flattened) != len(set(flattened)) or set(flattened) != set(sample):
        failures.append(f"slice_shard must partition input disjointly: {slices}")
    if failures:
        print("impact selector self-test failed:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("impact selector self-test OK (BFS, hub inheritance, fail closed, static).")
    return 0


def write_github_output(suites: list[str]) -> None:
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if not gh_out:
        return
    shard_count = plan_shard_count(len(suites))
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
        help="Optional K/N round-robin slice over the sorted impacted suites",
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

    if args.shard:
        parts = args.shard.split("/")
        if len(parts) != 2 or not all(p.isdigit() for p in parts):
            print(f"Invalid --shard {args.shard!r}; expected K/N.", file=sys.stderr)
            return 2
        shard_index, shard_total = int(parts[0]), int(parts[1])
        try:
            suites = slice_shard(suites, shard_index, shard_total)
        except ValueError as error:
            print(f"Invalid --shard {args.shard!r}: {error}", file=sys.stderr)
            return 2

    if args.github_output:
        write_github_output(suites)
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
