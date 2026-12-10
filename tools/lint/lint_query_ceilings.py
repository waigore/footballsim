#!/usr/bin/env python3
"""Guard cold-open query ceilings: shrink-only, and raises need a Design Record.

The store tools/arch/query_ceilings.json maps surface_id -> max cold-open
queries. New surfaces may be added; existing ceilings may only fall unless the
change cites a DR-YYYYMMDD-NN (in the PR body or the store's JSON). A recorded
surface may not disappear without its code.

Two modes:

* PR diff guard (default): compare the store against the base ref.
* Measured sweep (``--measured``): compare the headless tier-2 sweep output
  against the store. Regressions and skipped surfaces fail; new or cheaper
  surfaces write a ratcheted candidate for an agent to land in a small PR.

The target for a surface is ``0`` when it measured zero queries, otherwise
``measured + 2`` headroom.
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
NOTE = (
    "surface_id -> max cold-open SQLite queries. 0 stays 0; otherwise "
    "target = measured + 2. Shrink-only; a raise needs a cited Design Record. "
    "See DR-20261209-03."
)
HEADROOM = 2


def target(measured: int) -> int:
    return 0 if measured == 0 else measured + HEADROOM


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
        if surface not in head and not justified:
            failures.append(
                f"{PATH_REL}: {surface} ceiling removed; remove the surface with its code "
                "and cite a Design Record"
            )
    return failures


def evaluate(stored: dict[str, int], measured: dict[str, int]) -> tuple[
        list[str], dict[str, int], dict[str, int]]:
    """Return (failures, ratchet, candidate) for one cold-open sweep."""
    failures: list[str] = []
    ratchet: dict[str, int] = {}
    for surface in sorted(measured):
        value = int(measured[surface])
        if value < 0:
            failures.append(f"{surface}: negative measured query count {value}")
            continue
        if surface not in stored:
            ratchet[surface] = target(value)
            continue
        ceiling = stored[surface]
        if value > ceiling:
            failures.append(
                f"{surface}: measured {value} cold-open queries > ceiling {ceiling}"
            )
        elif target(value) < ceiling:
            ratchet[surface] = target(value)
    for surface in sorted(stored):
        if surface not in measured:
            failures.append(
                f"{surface}: recorded surface was not measured; remove its ceiling "
                "with its code or restore the surface"
            )
    candidate = dict(stored)
    candidate.update(ratchet)
    return failures, ratchet, candidate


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


def _top_queries(traces: dict, surface: str, limit: int = 5) -> list[str]:
    rows = traces.get(surface, {})
    if not isinstance(rows, dict):
        return []
    ordered = sorted(rows.items(), key=lambda pair: int(pair[1]), reverse=True)
    return [f"{count}× {sql}" for sql, count in ordered[:limit]]


def _write_store(path: str, surfaces: dict[str, int]) -> None:
    doc = {"_note": NOTE, "surfaces": {key: surfaces[key] for key in sorted(surfaces)}}
    Path(path).write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")


def _measured(argv_measured: str) -> tuple[dict[str, int], dict]:
    text = Path(argv_measured).read_text(encoding="utf-8")
    data = json.loads(text)
    surfaces = data.get("surfaces", {}) if isinstance(data, dict) else {}
    measured = {str(key): int(value) for key, value in surfaces.items()}
    traces = data.get("traces", {}) if isinstance(data, dict) else {}
    return measured, traces if isinstance(traces, dict) else {}


def self_test() -> int:
    cases: list[tuple[dict[str, int], dict[str, int], str, bool]] = [
        ({}, {"league:hub": 4}, "", False),
        ({"league:hub": 4}, {"league:hub": 4}, "", False),
        ({"league:hub": 4}, {"league:hub": 2}, "", False),
        ({"league:hub": 4}, {"league:hub": 6}, "", True),
        ({"league:hub": 4}, {"league:hub": 6}, "DR-20261209-03", False),
        ({"league:hub": 4}, {}, "", True),
        ({"league:hub": 4}, {}, "DR-20261209-03", False),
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
    measure_cases: list[tuple[dict[str, int], dict[str, int], bool, dict[str, int]]] = [
        ({}, {"league:hub": 0}, False, {"league:hub": 0}),
        ({}, {"league:hub": 5}, False, {"league:hub": 7}),
        ({"league:hub": 9}, {"league:hub": 9}, False, {}),
        ({"league:hub": 9}, {"league:hub": 10}, True, {}),
        ({"league:hub": 9}, {"league:hub": 4}, False, {"league:hub": 6}),
        ({"league:hub": 9}, {"league:table": 3}, True, {"league:table": 5}),
    ]
    for stored, measured, want_fail, want_ratchet in measure_cases:
        failures, ratchet, candidate = evaluate(stored, measured)
        if bool(failures) != want_fail or ratchet != want_ratchet:
            failed += 1
            print(
                f"self-test FAIL stored={stored} measured={measured}: "
                f"expected fail={want_fail} ratchet={want_ratchet}, "
                f"got fail={bool(failures)} ratchet={ratchet} candidate={candidate}",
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
    parser.add_argument("--measured", default=None,
                        help="Tier-2 sweep JSON with cold-open counts.")
    parser.add_argument("--write-candidate", default=None,
                        help="Write the ratcheted store here when surfaces changed.")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

    head_path = ROOT / args.path
    if not head_path.is_file():
        print(f"{args.path}: missing ceilings store", file=sys.stderr)
        return 1
    head_text = head_path.read_text(encoding="utf-8")
    head = load_surfaces(head_text)

    if args.measured:
        measured, traces = _measured(args.measured)
        failures, ratchet, candidate = evaluate(head, measured)
        for surface in sorted(ratchet):
            print(f"RATCHET {surface} {head.get(surface, '-')} -> {ratchet[surface]}")
        if failures:
            print("Query ceiling sweep failures:", file=sys.stderr)
            for line in failures:
                print(f"  {line}", file=sys.stderr)
                surface = line.split(":", 1)[0]
                for query in _top_queries(traces, surface):
                    print(f"    {query}", file=sys.stderr)
            return 1
        if ratchet and args.write_candidate:
            _write_store(args.write_candidate, candidate)
            print(f"Query ceiling candidate written: {args.write_candidate}")
        print(f"Query ceiling sweep OK ({len(measured)} surfaces).")
        return 0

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
