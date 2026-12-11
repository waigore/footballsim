#!/usr/bin/env python3
"""Fail a columnar table that lets its column-label band scroll away.

The product rule is [DR-20261209-02]: every scrollable columnar table keeps its
column labels readable while the rows move, on phone and desktop, and the season
TABLES sheet names a clipped list with the shared `MORE BELOW` cue.

The registry in `data/sticky_heads.json` names the allowlisted column-head and
caption kinds, the items that must emit `"sticky": true`, the table layouts that
must lay a sticky head before their data rows, and the body/cue wiring. This
lint fails closed on a new column-head kind unless the registry is bumped.

`--self-test` proves the rules catch a scrolling head and pass a sticky one.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "data" / "sticky_heads.json"
SEARCH_DIRS = ("scripts", "ui")
STICKY = '"sticky": true'
KIND_RE = re.compile(r'"kind"\s*:\s*"([a-z_]+)"')
COLUMN_HEAD_RE = re.compile(r"(^|_)head$")

GOOD_SAMPLE = """items.append({"id": "", "kind": "head", "sticky": true,
	"rect": Rect2(0.0, 0.0, 10.0, 10.0)})"""

BAD_SAMPLE = """items.append({"id": "", "kind": "head",
	"rect": Rect2(0.0, 0.0, 10.0, 10.0)})"""

NEW_KIND_SAMPLE = """items.append({"id": "", "kind": "season_head", "sticky": true,
	"rect": Rect2(0.0, 0.0, 10.0, 10.0)})"""

EXEMPT_SAMPLE = """items.append({"id": "", "kind": "round_head",
	"rect": Rect2(0.0, 0.0, 10.0, 10.0)})"""


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def item_blocks(source: str, kind: str) -> list[str]:
    """Return the balanced {...} item blocks that emit `"kind": "<kind>"`."""
    out: list[str] = []
    for match in re.finditer(r'"kind"\s*:\s*"%s"' % re.escape(kind), source):
        start = match.start()
        while start > 0 and source[start] not in "([{":
            start -= 1
        depth = 0
        for index in range(start, len(source)):
            char = source[index]
            if char in "([{":
                depth += 1
            elif char in ")]}":
                depth -= 1
                if depth == 0:
                    out.append(source[start:index + 1])
                    break
    return out


def emitter_faults(source: str, kind: str) -> list[str]:
    faults: list[str] = []
    blocks = item_blocks(source, kind)
    if not blocks:
        faults.append(f'no `"kind": "{kind}"` item is emitted')
        return faults
    for block in blocks:
        if STICKY not in block:
            faults.append(f'`{kind}` item does not carry `"sticky": true`')
    return faults


def column_head_kinds(source: str) -> list[str]:
    return sorted(set(KIND_RE.findall(source)))


def kind_faults(source: str, allowed: list[str]) -> list[str]:
    faults: list[str] = []
    for kind in column_head_kinds(source):
        if COLUMN_HEAD_RE.search(kind) and kind not in allowed:
            faults.append(f'column-head kind `{kind}` is outside the registry')
    return faults


def registry_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    kinds = [str(kind) for kind in registry.get("kinds", [])]
    if not kinds:
        faults.append("the registry lists no sticky kinds")
    for entry in registry.get("emitters", []):
        rel = str(entry.get("path", ""))
        if rel == "" or not (ROOT / rel).exists():
            faults.append(f"registry names a missing emitter: {rel}")
        for kind in entry.get("kinds", []):
            if str(kind) not in kinds:
                faults.append(f"emitter {rel} uses unregistered kind `{kind}`")
    for layout in registry.get("layouts", []):
        for key in ("head", "rows"):
            rel = str(layout.get(key, ""))
            if rel == "" or not (ROOT / rel).exists():
                faults.append(f"layout {layout.get('name', '?')} names a missing file: {rel}")
        if str(layout.get("head_kind", "")) not in kinds:
            faults.append(f"layout {layout.get('name', '?')} uses an unregistered head kind")
    for key in ("body", "cue"):
        rel = str(registry.get(key, {}).get("path", ""))
        if rel == "" or not (ROOT / rel).exists():
            faults.append(f"registry names a missing {key} file: {rel}")
    return faults


def emitter_registry_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    for entry in registry.get("emitters", []):
        rel = str(entry.get("path", ""))
        if not (ROOT / rel).exists():
            continue
        source = read(rel)
        for kind in entry.get("kinds", []):
            for fault in emitter_faults(source, str(kind)):
                faults.append(f"{rel}: {fault}")
    return faults


def kind_registry_faults(registry: dict) -> list[str]:
    allowed = [str(kind) for kind in registry.get("kinds", [])]
    allowed += [str(kind) for kind in registry.get("exempt", [])]
    faults: list[str] = []
    for folder in SEARCH_DIRS:
        base = ROOT / folder
        for path in sorted(base.rglob("*.gd")):
            source = path.read_text(encoding="utf-8")
            for fault in kind_faults(source, allowed):
                faults.append(f"{path.relative_to(ROOT)}: {fault}")
    return faults


def layout_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    for layout in registry.get("layouts", []):
        name = str(layout.get("name", "?"))
        head_rel = str(layout.get("head", ""))
        rows_rel = str(layout.get("rows", ""))
        head_kind = str(layout.get("head_kind", ""))
        row_kind = str(layout.get("row_kind", ""))
        if not (ROOT / head_rel).exists() or not (ROOT / rows_rel).exists():
            continue
        head_source = read(head_rel)
        rows_source = read(rows_rel)
        for fault in emitter_faults(head_source, head_kind):
            faults.append(f"{name}: {fault}")
        if f'"kind": "{row_kind}"' not in rows_source:
            faults.append(f"{name}: no `{row_kind}` data rows are emitted")
            continue
        if head_rel == rows_rel:
            head_at = head_source.find(f'"kind": "{head_kind}"')
            rows_at = head_source.find(f'"kind": "{row_kind}"')
            if head_at < 0 or rows_at < 0 or head_at >= rows_at:
                faults.append(f"{name}: the sticky head does not precede its data rows")
    return faults


def marker_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    for key in ("body", "cue"):
        entry = registry.get(key, {})
        rel = str(entry.get("path", ""))
        if not (ROOT / rel).exists():
            continue
        source = read(rel)
        for marker in entry.get("markers", []):
            if str(marker) not in source:
                faults.append(f"{rel}: lost `{marker}` ({key})")
    return faults


def self_test() -> int:
    good = emitter_faults(GOOD_SAMPLE, "head")
    bad = emitter_faults(BAD_SAMPLE, "head")
    new_kind = kind_faults(NEW_KIND_SAMPLE, ["head", "eu_head", "caption"])
    exempt = kind_faults(EXEMPT_SAMPLE, ["head", "eu_head", "caption", "round_head"])
    ok = not good and bool(bad) and bool(new_kind) and not exempt
    print(f"self-test: sticky={'clean' if not good else 'FLAGGED'} "
          f"scrolling={'caught' if bad else 'MISSED'} "
          f"new-kind={'caught' if new_kind else 'MISSED'} "
          f"exempt={'clean' if not exempt else 'FLAGGED'}")
    return 0 if ok else 1


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--registry", default=str(REGISTRY))
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    registry_file = Path(args.registry)
    if not registry_file.exists():
        print(f"missing registry: {registry_file}", file=sys.stderr)
        return 1
    registry = json.loads(registry_file.read_text(encoding="utf-8"))
    faults = (
        registry_faults(registry)
        + emitter_registry_faults(registry)
        + kind_registry_faults(registry)
        + layout_faults(registry)
        + marker_faults(registry)
    )
    if faults:
        for fault in faults:
            print(f"sticky-heads: {fault}", file=sys.stderr)
        return 1
    print(f"sticky-heads: {len(registry.get('layouts', []))} table layouts clean")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
