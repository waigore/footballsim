#!/usr/bin/env python3
"""Guard cold-open query ceilings: shrink-only, and raises need a Design Record.

The store tools/arch/query_ceilings.json maps surface_id -> max cold-open
queries. New surfaces may be added; existing ceilings may only fall unless the
change cites a DR-YYYYMMDD-NN (in the PR body or the store's JSON). A recorded
surface may not disappear without its code.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATH_REL = "tools/arch/query_ceilings.json"
DR_RE = re.compile(r"DR-\d{8}-\d{2,3}")


def load_surfaces(text: str) -> dict[str, int]:
    data = json.loads(text)
    surfaces = data.get("surfaces", {}) if isinstance(data, dict) else {}
    out: dict[str, int] = {}
    for key, value in surfaces.items():
        if str(key).startswith("_"):
            continue
        out[str(key)] = int(value)
    return out


def check(base: dict[str, int], head: dict[str, int], body: str) -> list[str]:
    failures: list[str] = []
    justified = bool(DR_RE.search(body))
    for surface, ceiling in head.items():
        if surface in base and ceiling > base[surface] and not justified:
            failures.append(
                f"{PATH_REL}: {surface} ceiling raised "
                f"{base[surface]} -> {ceiling} without a cited Design Record"
            )
    for surface in base:
        if surface not in head:
            failures.append(
                f"{PATH_REL}: {surface} ceiling removed; remove the surface with its code"
            )
    return failures


def _git_show(ref: str, rel: str) -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", f"{ref}:{rel}"],
            cwd=ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def self_test() -> int:
    cases: list[tuple[dict[str, int], dict[str, int], str, bool]] = [
        ({}, {"league:hub": 4}, "", False),
        ({"league:hub": 4}, {"league:hub": 4}, "", False),
        ({"league:hub": 4}, {"league:hub": 2}, "", False),
        ({"league:hub": 4}, {"league:hub": 6}, "", True),
        ({"league:hub": 4}, {"league:hub": 6}, "DR-20261209-03", False),
        ({"league:hub": 4}, {}, "", True),
    ]
    failed = 0
    for base, head, body, want in cases:
        got = bool(check(base, head, body))
        if got != want:
            failed += 1
            print(
                f"self-test FAIL base={base} head={head} body={body!r}: "
                f"expected fail={want}, got={got}",
                file=sys.stderr,
            )
    if failed:
        print(f"self-test: {failed} case(s) wrong", file=sys.stderr)
        return 1
    print("lint_query_ceilings self-test OK.")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--base-ref", default="origin/main")
    parser.add_argument("--path", default=PATH_REL)
    parser.add_argument("--body", default=None, help="PR body file to scan for a DR id.")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

    head_path = ROOT / args.path
    if not head_path.is_file():
        print(f"{args.path}: missing ceilings store", file=sys.stderr)
        return 1
    head_text = head_path.read_text(encoding="utf-8")
    head = load_surfaces(head_text)

    base_text = _git_show(args.base_ref, args.path)
    base = load_surfaces(base_text) if base_text else {}

    body = ""
    if args.body:
        body_path = Path(args.body[1:] if args.body.startswith("@") else args.body)
        if body_path.is_file():
            body = body_path.read_text(encoding="utf-8")
    body += head_text

    failures = check(base, head, body)
    if failures:
        print("Query ceiling guard failures:", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("Query ceiling guard OK.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
