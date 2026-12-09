#!/usr/bin/env python3
"""Fail if tools/ holds leftover scripts, or a caller cites a retired tool path.

Two rules, both fail-closed:

1. Banned basenames under tools/** (theme shots, sweeps, CI/skill scripts OK):
   issueN_*.gd, checkN_*.gd, probe.gd / probeN.gd / probe_*.gd,
   test_*.gd, (tmp|scratch|debug)_*.gd
2. No workflow, doc, or skill cites a path in `tools/arch/forbidden_old_tool_paths.txt`.
   The one-cut family move (#1389) is final: no shims, no wrappers.

Real suites live in tests/. See AGENTS.md / docs/pull-requests.md.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "tools"
FORBIDDEN_PATH = ROOT / "tools" / "arch" / "forbidden_old_tool_paths.txt"

CALLER_GLOBS = (
    (".github/workflows", "*.yml"),
    ("docs", "*.md"),
    ("AGENTS.md", None),
    ("README.md", None),
)

BANNED: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"^issue\d+_.+\.gd$"), "issue evidence / probe"),
    (re.compile(r"^check\d+_.+\.gd$"), "issue check script"),
    (re.compile(r"^probe\.gd$"), "numbered probe"),
    (re.compile(r"^probe\d+\.gd$"), "numbered probe"),
    (re.compile(r"^probe_.+\.gd$"), "named probe"),
    (re.compile(r"^test_.+\.gd$"), "proto-test (use tests/)"),
    (re.compile(r"^(tmp|scratch|debug)_.+\.gd$"), "scratch script"),
    (re.compile(r"^.+_shots\.gd$"), "per-theme shot driver (use the catalogue)"),
    (re.compile(r"^.+_sweep\.gd$"), "per-theme sweep driver (use the catalogue)"),
]


def forbidden_paths() -> list[str]:
    if not FORBIDDEN_PATH.is_file():
        return []
    out: list[str] = []
    for line in FORBIDDEN_PATH.read_text(encoding="utf-8").splitlines():
        text = line.strip()
        if text and not text.startswith("#"):
            out.append(text)
    return out


def caller_files() -> list[Path]:
    files: list[Path] = []
    for base, pattern in CALLER_GLOBS:
        path = ROOT / base
        if pattern is None:
            if path.is_file():
                files.append(path)
            continue
        if path.is_dir():
            files.extend(sorted(path.rglob(pattern)))
    return sorted(set(files))


def stale_path_hits() -> list[str]:
    banned = forbidden_paths()
    if not banned:
        return []
    hits: list[str] = []
    for path in caller_files():
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except OSError:
            continue
        rel = path.relative_to(ROOT)
        for number, line in enumerate(lines, 1):
            for needle in banned:
                if needle in line:
                    hits.append(f"{rel}:{number}: retired path {needle!r}")
    return hits


def iter_gd() -> list[Path]:
    if not TOOLS.is_dir():
        return []
    return sorted(p for p in TOOLS.rglob("*.gd") if p.is_file())


def banned_reason(name: str) -> str | None:
    for pattern, reason in BANNED:
        if pattern.match(name):
            return reason
    return None


def self_test() -> int:
    problems: list[str] = []
    present = forbidden_paths()
    if not present:
        problems.append("self-test: the forbidden-path list is empty")
    kept = "python tools/lint/lint_arch.py"
    if any(needle in kept for needle in present):
        problems.append("self-test: a kept path was listed as forbidden")
    if banned_reason("player_interest_shots.gd") is None:
        problems.append("self-test: a per-theme shot driver was not banned")
    if banned_reason("aggression_sweep.gd") is None:
        problems.append("self-test: a per-theme sweep driver was not banned")
    if banned_reason("league.gd") is not None:
        problems.append("self-test: a scenario module was banned")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: the forbidden-path list is non-empty and no kept path is banned")
    return 0


def main() -> int:
    hits: list[str] = []
    scanned = 0
    for path in iter_gd():
        scanned += 1
        reason = banned_reason(path.name)
        if reason is None:
            continue
        rel = path.relative_to(ROOT)
        hits.append(f"{rel}: {reason}")

    stale = stale_path_hits()
    if hits or stale:
        print("Tools hygiene failures:", file=sys.stderr)
        for line in hits + stale:
            print(f"  {line}", file=sys.stderr)
        if hits:
            print(
                f"\n{len(hits)} leftover script(s) under tools/. "
                "Delete them, or promote suites to tests/ and theme shots "
                "without issueN_/probe_/test_ prefixes.",
                file=sys.stderr,
            )
        if stale:
            print(
                f"\n{len(stale)} caller(s) cite a retired tool path. "
                "Point them at the new family entrypoint; the cut has no wrappers.",
                file=sys.stderr,
            )
        return 1

    print(f"All {scanned} tools/**/*.gd filenames are clean and no caller cites a "
          f"retired tool path.")
    return 0


if __name__ == "__main__":
    if "--self-test" in sys.argv[1:]:
        raise SystemExit(self_test())
    raise SystemExit(main())
