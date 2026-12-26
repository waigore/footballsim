#!/usr/bin/env python3
"""Fail a scrolling body that forks its own trailing end gap.

The product rule is [DR-20261224-07]: every scrolling non-match page body adds
24 design units of trailing air on an axis only when the raw content extent
overflows the viewport, through `ChromeRhythm.SCROLL_END_PAD` and
`ChromeRhythm.scroll_extent`.

The registry in `data/scroll_surfaces.json` lists the page-body owners and the
explicit out-of-scope exemptions (strips and popup lists). The lint fails closed
on any unregistered scrolling surface in `scripts/ui/` or `ui/`, on a registered
body that does not use the shared helper, and on local `BOTTOM_PAD` or hardcoded
`+ 24.0` forks.

`--self-test` proves the rules catch unregistered surfaces and local forks while
registered page bodies and explicit exemptions pass.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "data" / "scroll_surfaces.json"
SEARCH_DIRS = ("scripts/ui", "ui")
SCROLL_RE = re.compile(
    r"(?m)^\s*(?:static\s+)?func\s+(?:max_scroll|max_hscroll)\s*\(|\bScrollContainer\b"
)
HELPER_TOKEN = "ChromeRhythm.scroll_extent("
PAD_TOKEN = "ChromeRhythm.SCROLL_END_PAD"
LOCAL_PAD_RE = re.compile(r"\bBOTTOM_PAD\b")
HARD_PAD_RE = re.compile(r"\+\s*24(?:\.0)?\b")

GOOD_BODY = """func max_scroll() -> float:
\treturn maxf(content_height - size.y, 0.0)

func content_height() -> float:
\treturn ChromeRhythm.scroll_extent(_content_h, size.y)
"""

BAD_UNREGISTERED = """func max_scroll() -> float:
\treturn maxf(_content_h - size.y, 0.0)
"""

BAD_LOCAL_PAD = GOOD_BODY + """const BOTTOM_PAD := 8.0
"""

BAD_HARDCODED = GOOD_BODY + """func fork(raw: float, view: float) -> float:
\treturn raw + 24.0 if raw > view else raw
"""

EXEMPT_STRIP = """func max_scroll() -> float:
\treturn maxf(content_w - view_w, 0.0)
"""


def is_scrolling_surface(source: str) -> bool:
    return bool(SCROLL_RE.search(source))


def body_faults(source: str) -> list[str]:
    faults: list[str] = []
    if HELPER_TOKEN not in source and PAD_TOKEN not in source:
        faults.append(
            "does not use ChromeRhythm.scroll_extent / ChromeRhythm.SCROLL_END_PAD"
        )
    if LOCAL_PAD_RE.search(source):
        faults.append("keeps a local BOTTOM_PAD fork")
    if HARD_PAD_RE.search(source):
        faults.append("adds a hardcoded + 24.0 trailing gap")
    return faults


def surface_faults(source: str, registered: bool, exempt: bool) -> list[str]:
    faults: list[str] = []
    if exempt:
        return faults
    if not registered:
        faults.append("unregistered scrolling surface")
        return faults
    return body_faults(source)


def registry_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    bodies = [str(entry.get("path", "")) for entry in registry.get("bodies", [])]
    exemptions = [str(entry.get("path", "")) for entry in registry.get("exemptions", [])]
    if not bodies:
        faults.append("the registry lists no page bodies")
    for label, entries in (("body", registry.get("bodies", [])),
            ("exemption", registry.get("exemptions", []))):
        for entry in entries:
            rel = str(entry.get("path", ""))
            path = ROOT / rel
            if rel == "" or not path.exists():
                faults.append(f"registry names a missing {label}: {rel}")
                continue
            if str(entry.get("why", "")).strip() == "":
                faults.append(f"{label} {rel} gives no reason")
            source = path.read_text(encoding="utf-8")
            if not is_scrolling_surface(source):
                faults.append(f"{rel}: registered {label} is not a scrolling surface")
    for rel in sorted(set(bodies) & set(exemptions)):
        faults.append(f"{rel}: listed as both a page body and an exemption")
    for label, entries in (("body", bodies), ("exemption", exemptions)):
        seen: set[str] = set()
        for rel in entries:
            if rel in seen:
                faults.append(f"{rel}: listed twice as a {label}")
            seen.add(rel)
    return faults


def surface_scan_faults(registry: dict) -> list[str]:
    bodies = {str(entry.get("path", "")) for entry in registry.get("bodies", [])}
    exemptions = {str(entry.get("path", "")) for entry in registry.get("exemptions", [])}
    faults: list[str] = []
    for folder in SEARCH_DIRS:
        base = ROOT / folder
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.gd")):
            rel = path.relative_to(ROOT).as_posix()
            source = path.read_text(encoding="utf-8")
            if not is_scrolling_surface(source):
                continue
            for fault in surface_faults(source, rel in bodies, rel in exemptions):
                faults.append(f"{rel}: {fault}")
    return faults


def self_test() -> int:
    registered_clean = surface_faults(GOOD_BODY, registered=True, exempt=False)
    unregistered = surface_faults(BAD_UNREGISTERED, registered=False, exempt=False)
    exempt_clean = surface_faults(EXEMPT_STRIP, registered=False, exempt=True)
    local_pad = surface_faults(BAD_LOCAL_PAD, registered=True, exempt=False)
    hard_pad = surface_faults(BAD_HARDCODED, registered=True, exempt=False)
    ok = (
        not registered_clean
        and bool(unregistered)
        and not exempt_clean
        and bool(local_pad)
        and bool(hard_pad)
    )
    print(
        f"self-test: registered={'clean' if not registered_clean else 'FLAGGED'} "
        f"unregistered={'caught' if unregistered else 'MISSED'} "
        f"exempt={'clean' if not exempt_clean else 'FLAGGED'} "
        f"local-pad={'caught' if local_pad else 'MISSED'} "
        f"hardcoded={'caught' if hard_pad else 'MISSED'}"
    )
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
    faults = registry_faults(registry) + surface_scan_faults(registry)
    if faults:
        for fault in faults:
            print(f"scroll-pad: {fault}", file=sys.stderr)
        return 1
    print(
        f"scroll-pad: {len(registry.get('bodies', []))} page bodies, "
        f"{len(registry.get('exemptions', []))} exemptions clean"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
