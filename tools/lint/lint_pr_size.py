#!/usr/bin/env python3
"""Fail when a PR is too large for the tier-1 test budget (≤8 min).

Deterministic caps vs merge-base (docs/pull-requests.md, docs/testing.md):

- changed files (skip ``*.uid``)
- diff churn (additions + deletions; skip ``*.uid``)
- impacted suite count from ``tests/impact_map.toml`` (``ALL`` always fails)

Agents must run this before opening a PR and split or remap when it fails.

Usage:
    python tools/lint/lint_pr_size.py --base origin/main
    python tools/lint/lint_pr_size.py --base origin/main --estimate
    python tools/lint/lint_pr_size.py --self-test
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "ci"))
import select_impacted_tests as impact  # noqa: E402

MAX_FILES = 64
MAX_CHURN = 2880
MAX_SUITES = 38


def _skip_path(path: str) -> bool:
    return path.endswith(".uid")


def _git_numstat(base_ref: str) -> list[tuple[int, int, str]]:
    """Return (additions, deletions, path) rows vs merge-base(base_ref, HEAD)."""
    try:
        out = subprocess.check_output(
            ["git", "diff", "--numstat", f"{base_ref}...HEAD"],
            cwd=ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except subprocess.CalledProcessError:
        return []
    rows: list[tuple[int, int, str]] = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        add_s, del_s, path = parts[0], parts[1], parts[2]
        if "\t" in path or path.startswith("{"):
            # rename numstat can be odd; take the last path segment field
            path = parts[-1]
        if add_s == "-" or del_s == "-":
            # binary
            add_n, del_n = 0, 0
        else:
            add_n, del_n = int(add_s), int(del_s)
        rows.append((add_n, del_n, path))
    # Working tree dirt (unstaged / untracked) so local --estimate matches intent.
    for cmd in (
        ["git", "diff", "--numstat", "HEAD"],
        ["git", "ls-files", "--others", "--exclude-standard"],
    ):
        try:
            extra = subprocess.check_output(
                cmd, cwd=ROOT, text=True, stderr=subprocess.DEVNULL
            )
        except subprocess.CalledProcessError:
            continue
        if cmd[1] == "ls-files":
            for path in extra.splitlines():
                path = path.strip()
                if path:
                    rows.append((0, 0, path))
            continue
        for line in extra.splitlines():
            parts = line.split("\t")
            if len(parts) < 3:
                continue
            add_s, del_s, path = parts[0], parts[1], parts[2]
            if add_s == "-" or del_s == "-":
                add_n, del_n = 0, 0
            else:
                add_n, del_n = int(add_s), int(del_s)
            rows.append((add_n, del_n, path))
    return rows


def measure(base_ref: str, mapping: dict | None = None) -> dict:
    mapping = mapping if mapping is not None else impact.load_map()
    rows = _git_numstat(base_ref)
    files: set[str] = set()
    churn = 0
    for add_n, del_n, path in rows:
        if _skip_path(path):
            continue
        files.add(path)
        churn += add_n + del_n
    impact_paths = impact._git_diff_names(base_ref)
    full, suites, unmapped = impact.select(impact_paths, mapping)
    return {
        "files": len(files),
        "churn": churn,
        "full": full,
        "suites": 0 if full else len(suites),
        "unmapped": unmapped,
        "paths": sorted(files),
        "suite_list": suites,
    }


def evaluate(stats: dict,
             max_files: int = MAX_FILES,
             max_churn: int = MAX_CHURN,
             max_suites: int = MAX_SUITES) -> list[str]:
    problems: list[str] = []
    if stats["unmapped"]:
        problems.append(
            "impact map has unmapped changed paths — add a narrow rule before sizing"
        )
        return problems
    if stats["full"]:
        problems.append(
            f"impact selection is ALL (cap {max_suites} suites) — remap off full=true "
            "or split the PR"
        )
    if stats["files"] > max_files:
        problems.append(
            f"{stats['files']} changed files (max {max_files}) — split the PR"
        )
    if stats["churn"] > max_churn:
        problems.append(
            f"{stats['churn']} lines changed (max {max_churn}) — split the PR"
        )
    if not stats["full"] and stats["suites"] > max_suites:
        problems.append(
            f"{stats['suites']} impacted suites (max {max_suites}) — narrow the "
            "impact map or split the PR"
        )
    return problems


def format_summary(stats: dict,
                    max_files: int = MAX_FILES,
                    max_churn: int = MAX_CHURN,
                    max_suites: int = MAX_SUITES) -> str:
    suite_part = "ALL" if stats["full"] else str(stats["suites"])
    return (
        f"PR size: {stats['files']} files (max {max_files}), "
        f"{stats['churn']} churn (max {max_churn}), "
        f"{suite_part} suites (max {max_suites})"
    )


def self_test() -> int:
    problems: list[str] = []
    clean = {"files": 3, "churn": 40, "full": False, "suites": 5, "unmapped": []}
    if evaluate(clean):
        problems.append("self-test: clean stats should pass")
    big_files = {**clean, "files": MAX_FILES + 1}
    if not any("files" in p for p in evaluate(big_files)):
        problems.append("self-test: over-file cap not caught")
    big_churn = {**clean, "churn": MAX_CHURN + 1}
    if not any("lines" in p for p in evaluate(big_churn)):
        problems.append("self-test: over-churn cap not caught")
    big_suites = {**clean, "suites": MAX_SUITES + 1}
    if not any("suites" in p for p in evaluate(big_suites)):
        problems.append("self-test: over-suite cap not caught")
    full = {**clean, "full": True, "suites": 0}
    if not any("ALL" in p for p in evaluate(full)):
        problems.append("self-test: ALL selection not caught")
    if _skip_path("scripts/foo.gd.uid") is not True:
        problems.append("self-test: .uid should be skipped")
    if _skip_path("scripts/foo.gd") is not False:
        problems.append("self-test: .gd must count")
    # Import / mapping still loads.
    try:
        impact.load_map()
    except Exception as error:  # noqa: BLE001
        problems.append(f"self-test: impact map failed to load ({error})")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print(
        f"self-test: PR size caps files≤{MAX_FILES} churn≤{MAX_CHURN} "
        f"suites≤{MAX_SUITES}; ALL fails"
    )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base",
        default="",
        help="Git ref for merge-base diff (default: origin/main or GITHUB_BASE_REF)",
    )
    parser.add_argument(
        "--estimate",
        action="store_true",
        help="Print the size summary even when under cap (still fails when over)",
    )
    parser.add_argument("--max-files", type=int, default=MAX_FILES)
    parser.add_argument("--max-churn", type=int, default=MAX_CHURN)
    parser.add_argument("--max-suites", type=int, default=MAX_SUITES)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

    base = args.base.strip()
    if not base:
        env_base = os.environ.get("GITHUB_BASE_REF", "").strip()
        base = f"origin/{env_base}" if env_base else "origin/main"

    stats = measure(base)
    print(format_summary(stats, args.max_files, args.max_churn, args.max_suites))
    if args.estimate and not stats["full"] and stats["suite_list"]:
        preview = stats["suite_list"][:8]
        more = len(stats["suite_list"]) - len(preview)
        print("suites: " + ", ".join(preview) + (f" (+{more} more)" if more > 0 else ""))

    problems = evaluate(stats, args.max_files, args.max_churn, args.max_suites)
    if stats["unmapped"]:
        for path in stats["unmapped"][:20]:
            print(f"  unmapped: {path}", file=sys.stderr)
    for problem in problems:
        print(f"FAIL {problem}", file=sys.stderr)
    if problems:
        print(
            "Split into stacked PRs, or remap to the narrowest impact domains "
            "before opening/updating the PR.",
            file=sys.stderr,
        )
        return 1
    if args.estimate:
        print("estimate: under cap — OK to open one PR for this diff")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
