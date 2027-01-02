#!/usr/bin/env python3
"""Select E2E runner scripts from tools/e2e/e2e_manifest.toml based on git diff.

Usage:
    python tools/ci/select_e2e.py --tier pr --base origin/main
    python tools/ci/select_e2e.py --tier tier2 --base <sha> --name custom-clubs
    python tools/ci/select_e2e.py --tier pr --all
    python tools/ci/select_e2e.py --self-test
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import subprocess
import sys
import tempfile
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:
    import tomli as tomllib  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
MANIFEST_REL = "tools/e2e/e2e_manifest.toml"


def load_entries(manifest_path: Path) -> list[dict]:
    data = tomllib.loads(manifest_path.read_text(encoding="utf-8"))
    return [e for e in (data.get("e2e") or []) if isinstance(e, dict)]


def match_glob(path: str, pattern: str) -> bool:
    norm = path.replace("\\", "/").removeprefix("./")
    pat = pattern.replace("\\", "/").removeprefix("./")
    if "**" in pat:
        parts = pat.split("**/")
        if len(parts) == 2 and parts[0] == "":
            return fnmatch.fnmatch(norm, parts[1]) or fnmatch.fnmatch(norm, "*/" + parts[1])
        if len(parts) == 2:
            prefix, rest = parts
            if not norm.startswith(prefix):
                return False
            rem = norm[len(prefix):]
            return fnmatch.fnmatch(rem, rest) or fnmatch.fnmatch(rem, "*/" + rest)
        if pat.endswith("/**"):
            prefix = pat[:-3].rstrip("/") + "/"
            return norm.startswith(prefix)
    return fnmatch.fnmatch(norm, pat)


def tier_matches(entry_tier: str, wanted_tier: str) -> bool:
    if wanted_tier == "all":
        return True
    if wanted_tier == "pr":
        return entry_tier in ("pr", "pr_and_tier2")
    if wanted_tier == "pr-smoke":
        return entry_tier == "pr"
    if wanted_tier == "tier2":
        return entry_tier in ("tier2", "pr_and_tier2", "pr_scoped_and_tier2")
    if wanted_tier == "tier2-only":
        return entry_tier in ("tier2", "pr_and_tier2")
    return entry_tier == wanted_tier


def _entry_globs(entry: dict, wanted_tier: str) -> list[str]:
    if wanted_tier in ("pr", "pr-smoke") and entry.get("pr_paths") is not None:
        return [str(p) for p in (entry.get("pr_paths") or [])]
    return [str(p) for p in (entry.get("paths") or [])]


def _is_non_addon_uid(path: str) -> bool:
    norm = path.replace("\\", "/")
    return norm.endswith(".uid") and not norm.startswith("addons/")


def select_entries(
    entries: list[dict],
    changed_paths: list[str],
    wanted_tier: str,
    select_all: bool = False,
    name_filter: str = "",
) -> list[dict]:
    changed_paths = [c for c in changed_paths if not _is_non_addon_uid(c)]
    selected: list[dict] = []
    for entry in entries:
        if name_filter and str(entry.get("name", "")) != name_filter:
            continue
        if not tier_matches(str(entry.get("tier", "")), wanted_tier):
            continue
        if select_all:
            selected.append(entry)
            continue
        globs = _entry_globs(entry, wanted_tier)
        if any(match_glob(c, g) for c in changed_paths for g in globs):
            selected.append(entry)
    return selected


def matrix_rows(entries: list[dict]) -> list[dict]:
    rows: list[dict] = []
    for entry in entries:
        budget = float(entry.get("budget_seconds") or 0)
        rows.append(
            {
                "name": str(entry.get("name", "")),
                "script": str(entry.get("script", "")),
                "budget_seconds": int(budget),
                "budget_minutes": int((budget + 59) // 60) + 4,
            }
        )
    return rows


def git_changed_paths(root: Path, base_ref: str) -> list[str]:
    try:
        out = subprocess.check_output(
            ["git", "diff", "--name-only", "--diff-filter=ACMRD", f"{base_ref}...HEAD"],
            cwd=root,
            text=True,
            stderr=subprocess.DEVNULL,
        )
        return [ln.strip().replace("\\", "/") for ln in out.splitlines() if ln.strip()]
    except (subprocess.CalledProcessError, FileNotFoundError):
        return []


def self_test() -> int:
    problems: list[str] = []
    entries = [
        {"name": "derby", "script": "tools/e2e/e2e_smoke.gd", "tier": "pr", "paths": ["scripts/sim/match/**"]},
        {"name": "leagues", "script": "tools/e2e/all_leagues.gd", "tier": "pr", "paths": ["scripts/sim/league/**"]},
        {"name": "clubs", "script": "tools/e2e/custom_clubs_e2e.gd", "tier": "tier2", "paths": ["scripts/sim/custom_clubs/**"]},
        {
            "name": "god",
            "script": "tools/e2e/god_actions_e2e.gd",
            "tier": "pr_and_tier2",
            "pr_paths": ["scripts/ui/action_authority.gd"],
            "paths": ["scripts/ui/**"],
        },
        {"name": "ui", "script": "tools/e2e/ui_playtest.gd", "tier": "pr_scoped_and_tier2", "paths": ["scripts/ui/**"]},
    ]
    if [e["name"] for e in select_entries(entries, ["scripts/ui/foo.gd"], "pr")] != []:
        problems.append("UI-only change must select 0 pr E2E legs")
    if [e["name"] for e in select_entries(entries, ["scripts/ui/foo.gd"], "tier2-only")] != ["god"]:
        problems.append("broad paths change must still select pr_and_tier2 leg on tier2-only")
    if [e["name"] for e in select_entries(entries, ["scripts/ui/foo.gd"], "tier2")] != ["god", "ui"]:
        problems.append("broad paths change must select pr_and_tier2 and pr_scoped_and_tier2 on tier2")
    if [e["name"] for e in select_entries(entries, ["scripts/ui/action_authority.gd"], "pr")] != ["god"]:
        problems.append("narrow pr_paths change must select pr_and_tier2 leg on pr")
    if [e["name"] for e in select_entries(entries, ["scripts/sim/match/ball.gd"], "pr")] != ["derby"]:
        problems.append("match change must select derby only")
    if [e["name"] for e in select_entries(entries, ["scripts/sim/custom_clubs/x.gd"], "tier2")] != ["clubs"]:
        problems.append("custom_clubs change must select clubs on tier2")
    if [e["name"] for e in select_entries(entries, [], "tier2", select_all=True)] != ["clubs", "god", "ui"]:
        problems.append("--all --tier tier2 must return tier2, pr_and_tier2, and pr_scoped_and_tier2 legs")
    if [e["name"] for e in select_entries(entries, [], "tier2-only", select_all=True)] != ["clubs", "god"]:
        problems.append("--all --tier tier2-only must return tier2 and pr_and_tier2 legs")
    if [e["name"] for e in select_entries(entries, ["scripts/ui/foo.gd"], "tier2-only", select_all=False)] != ["god"]:
        problems.append("tier2-only must not select pr_scoped_and_tier2 legs")
    payload = json.loads(json.dumps(select_entries(entries, [], "tier2-only", select_all=True), indent=2))
    if [row.get("name") for row in payload] != ["clubs", "god"]:
        problems.append(f"tier2-only JSON output wrong: {payload}")
    if [e["name"] for e in select_entries(entries, [], "pr", select_all=True)] != ["derby", "leagues", "god"]:
        problems.append("--all --tier pr must return pr and pr_and_tier2 legs")
    if [e["name"] for e in select_entries(entries, [], "pr-smoke", select_all=True)] != ["derby", "leagues"]:
        problems.append("--all --tier pr-smoke must return only strict pr legs")
    if [e["name"] for e in select_entries(entries, ["scripts/sim/match/ball.gd.uid"], "pr")] != []:
        problems.append("a non-addon match .uid change must select 0 pr E2E legs")
    if [e["name"] for e in select_entries(entries, ["scripts/ui/foo.gd.uid"], "pr")] != []:
        problems.append("a non-addon UI .uid change must select 0 pr E2E legs")
    if not match_glob("scripts/sim/match/a/b.gd", "scripts/sim/match/**"):
        problems.append("recursive ** glob match failed")
    if match_glob("scripts/ui/a.gd", "scripts/sim/match/**"):
        problems.append("recursive ** glob overmatched")
    rows = matrix_rows(
        [
            {"name": "clubs", "script": "tools/e2e/custom_clubs_e2e.gd", "tier": "tier2", "budget_seconds": 180},
            {"name": "big", "script": "tools/e2e/big.gd", "tier": "tier2", "budget_seconds": 900},
        ]
    )
    if not rows or rows[0].get("budget_minutes") != 7 or rows[1].get("budget_minutes") != 19:
        problems.append(f"matrix rows wrong: {rows}")
    if problems:
        print("select-e2e self-test FAILED:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("select-e2e self-test OK (path scoping, tiers, tier2-only, JSON, ** globbing).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--tier", choices=("pr", "pr-smoke", "tier2", "tier2-only", "all"), default="pr")
    parser.add_argument("--base", default="origin/main")
    parser.add_argument("--name", default="")
    parser.add_argument("--all", action="store_true", dest="select_all")
    parser.add_argument("--format", choices=("lines", "json", "matrix"), default="lines")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

    entries = load_entries(ROOT / MANIFEST_REL)
    changed = [] if args.select_all else git_changed_paths(ROOT, args.base)
    selected = select_entries(entries, changed, args.tier, args.select_all, args.name)
    if args.format == "json":
        print(json.dumps(selected, indent=2))
    elif args.format == "matrix":
        print(json.dumps(matrix_rows(selected), separators=(",", ":")))
    else:
        for e in selected:
            print(str(e["script"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
