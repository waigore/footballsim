#!/usr/bin/env python3
"""Fail on PLDatabase.row/rows/execute calls inside sim/data loops (#1456).

Rules (see Design Record DR-20261209-03):
- Scan scripts/sim/** and scripts/data/** for `for` / `while` loop bodies that
  call PLDatabase.row / rows / execute.
- Exclude scripts/data/pl_db.gd (the chunked batch driver).
- Exclude whole lifecycle filename categories: *_migrate.gd, *_ddl*.gd,
  *_schema.gd, *_boot.gd, *_bootstrap.gd, *_archive.gd.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCAN_ROOTS = (ROOT / "scripts" / "sim", ROOT / "scripts" / "data")

EXCLUDE_FILES = {"scripts/data/pl_db.gd"}
EXCLUDE_SUFFIXES = (
    "_migrate.gd",
    "_schema.gd",
    "_boot.gd",
    "_bootstrap.gd",
    "_archive.gd",
)
EXCLUDE_DDL_RE = re.compile(r"_ddl.*\.gd$")

CALL_RE = re.compile(r"\bPLDatabase\s*\.\s*(row|rows|execute)\s*\(")
LOOP_RE = re.compile(r"^(?P<indent>[ \t]*)(?:for|while)\b")


def is_excluded(rel: str) -> bool:
    if rel in EXCLUDE_FILES:
        return True
    name = Path(rel).name
    if name.endswith(EXCLUDE_SUFFIXES):
        return True
    return bool(EXCLUDE_DDL_RE.search(name))


def _indent_width(line: str) -> int:
    width = 0
    for ch in line:
        if ch == "\t":
            width += 4
        elif ch == " ":
            width += 1
        else:
            break
    return width


def _inline_body_start(line: str) -> int:
    """Return the index just after a top-level ':' that starts an inline body."""
    quote = ""
    depth = 0
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if quote:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = ""
            i += 1
            continue
        if ch in "\"'":
            quote = ch
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth = max(0, depth - 1)
        elif ch == ":" and depth == 0:
            if line[i + 1 :].strip():
                return i + 1
        i += 1
    return -1


def scan_text(rel: str, text: str) -> list[tuple[int, str]]:
    """Return (line, call) for each SQL call inside a loop body."""
    if is_excluded(rel):
        return []
    lines = text.splitlines()
    hits: set[tuple[int, str]] = set()
    for index, line in enumerate(lines):
        match = LOOP_RE.match(line)
        if not match:
            continue
        loop_indent = _indent_width(match.group("indent"))
        inline = _inline_body_start(line)
        if inline != -1:
            for call in CALL_RE.findall(line[inline:]):
                hits.add((index + 1, call))
        body_indent = None
        for offset in range(index + 1, len(lines)):
            body = lines[offset]
            if not body.strip():
                continue
            width = _indent_width(body)
            if width <= loop_indent:
                break
            if body_indent is None:
                body_indent = width
            if width >= body_indent:
                for call in CALL_RE.findall(body):
                    hits.add((offset + 1, call))
    return sorted(hits)


def iter_targets() -> list[Path]:
    paths: list[Path] = []
    for root in SCAN_ROOTS:
        if root.is_dir():
            paths.extend(sorted(root.rglob("*.gd")))
    return paths


def scan_tree() -> list[str]:
    failures: list[str] = []
    for path in iter_targets():
        rel = path.relative_to(ROOT).as_posix()
        if is_excluded(rel):
            continue
        text = path.read_text(encoding="utf-8")
        for line, call in scan_text(rel, text):
            failures.append(
                f"{rel}:{line}: PLDatabase.{call} inside a for/while loop; "
                f"batch or set-base the query"
            )
    return failures


def self_test() -> int:
    cases: list[tuple[str, str, int]] = [
        ("scripts/sim/demo.gd", "for x in y:\n\tPLDatabase.execute(\"SQL\")\n", 1),
        ("scripts/sim/demo.gd", "while cond:\n\tvar r := PLDatabase.row(\"SQL\")\n", 1),
        ("scripts/sim/demo.gd", "for x in y: PLDatabase.execute(\"SQL\")\n", 1),
        ("scripts/sim/demo.gd", "for row in PLDatabase.rows(\"SQL\"):\n\tpass\n", 0),
        ("scripts/sim/demo.gd", "PLDatabase.execute(\"SQL\")\n", 0),
        (
            "scripts/sim/demo.gd",
            "for x in y:\n\tfor z in w:\n\t\tPLDatabase.execute(\"SQL\")\n",
            1,
        ),
        ("scripts/sim/demo.gd", "for x in y:\n\tvar q := state.query\n", 0),
        ("scripts/data/foo_migrate.gd", "for x in y:\n\tPLDatabase.execute(\"SQL\")\n", 0),
        ("scripts/data/foo_ddl_extra.gd", "for x in y:\n\tPLDatabase.row(\"SQL\")\n", 0),
        ("scripts/data/pl_db.gd", "for x in y:\n\tPLDatabase.execute(\"SQL\")\n", 0),
    ]
    failed = 0
    for rel, text, want in cases:
        got = len(scan_text(rel, text))
        if got != want:
            failed += 1
            print(f"self-test FAIL {rel!r}: expected {want} hit(s), got {got}", file=sys.stderr)
    if failed:
        print(f"self-test: {failed} case(s) wrong", file=sys.stderr)
        return 1
    print("lint_sql_loops self-test OK.")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true", help="Prove the scanner samples.")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    failures = scan_tree()
    if failures:
        print("SQL loop lint failures:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        print(
            "\nUse PLDatabase.insert_many, WHERE id IN (...), CASE WHEN or the "
            "batch doors. See DR-20261209-03.",
            file=sys.stderr,
        )
        return 1
    print("lint_sql_loops OK (no sim/data loops query SQLite).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
