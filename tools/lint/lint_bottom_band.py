#!/usr/bin/env python3
"""Fail a UI surface that puts fixed content in the reserved bottom band.

Product rule: every screen reserves a full-width 56-unit bottom band above the
device safe-area inset, in every build, through `ChromeRhythm.BOTTOM_BAND_H` and
`ChromeRhythm.bottom_band_rect` / `ChromeRhythm.usable_bottom` /
`ChromeRhythm.band_reserve`.

The registry in `data/bottom_band_surfaces.json` lists the surface owners and
the explicit out-of-scope exemptions. The lint fails closed on any unregistered
bottom-anchored surface in `scripts/ui/` or `ui/`, on a registered surface that
does not use the shared helper, on a local bottom-band constant, on a
hard-coded bottom offset, and on a missing, duplicate, contradictory or
reasonless registry entry.

`--self-test` proves every rule catches its sample while a clean registered
surface and a justified exemption pass.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "data" / "bottom_band_surfaces.json"
SEARCH_DIRS = ("scripts/ui", "ui")
EXCLUDE_PATHS = {"scripts/ui/chrome_rhythm.gd"}
HELPER_TOKENS = (
    "ChromeRhythm.bottom_band_rect(",
    "ChromeRhythm.usable_bottom(",
    "ChromeRhythm.band_reserve(",
    "ChromeRhythm.BOTTOM_BAND_H",
)
BOTTOM_ANCHOR_RE = re.compile(r"\b(?:vp|viewport)\.y\s*-\s*[A-Za-z0-9_]")
LOCAL_BAND_RE = re.compile(
    r"(?m)^\s*const\s+(?:[A-Z0-9_]*_)?(?:BOTTOM_BAND(?:_H|_HEIGHT)?|BAND_H|BAND_BOTTOM)"
    r"\s*(?::=|=|:)"
)
HARD_BOTTOM_RE = re.compile(r"\b(?:vp|viewport)\.y\s*-\s*(\d+(?:\.\d+)?)")
HARD_OFFSET_MIN = 8.0

GOOD_SURFACE = """static func rect(vp: Vector2) -> Rect2:
\treturn Rect2(24.0, ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 44.0, 100.0, 44.0)
"""

BAD_NO_HELPER = """static func rect(vp: Vector2) -> Rect2:
\treturn Rect2(24.0, vp.y - 100.0, 100.0, 44.0)
"""

BAD_UNREGISTERED = """static func rect(vp: Vector2) -> Rect2:
\treturn Rect2(24.0, vp.y - 30.0, 100.0, 44.0)
"""

BAD_LOCAL_CONST = GOOD_SURFACE + """const BOTTOM_BAND_H := 56.0
"""

BAD_HARD_OFFSET = GOOD_SURFACE + """static func fork(vp: Vector2) -> float:
\treturn vp.y - 20.0
"""

BAD_EXEMPTION = """static func rect(vp: Vector2) -> Rect2:
\treturn Rect2(24.0, vp.y - 300.0, 100.0, 44.0)
"""


def helper_used(source: str) -> bool:
    return any(token in source for token in HELPER_TOKENS)


def is_band_surface(source: str) -> bool:
    return bool(BOTTOM_ANCHOR_RE.search(source)) or helper_used(source)


def hard_offsets(source: str) -> list[str]:
    out: list[str] = []
    for match in HARD_BOTTOM_RE.finditer(source):
        value = float(match.group(1))
        if value >= HARD_OFFSET_MIN:
            out.append(match.group(0).strip())
    return out


def surface_faults(source: str, registered: bool, exempt: bool) -> list[str]:
    if exempt:
        return []
    if not registered:
        return ["unregistered bottom-band surface"]
    faults: list[str] = []
    if not helper_used(source):
        faults.append(
            "does not use ChromeRhythm.bottom_band_rect / usable_bottom / band_reserve"
        )
    local = LOCAL_BAND_RE.search(source)
    if local:
        faults.append(f"keeps a local bottom-band constant: {local.group(0).strip()}")
    offsets = hard_offsets(source)
    if offsets:
        faults.append(f"anchors to a hard-coded bottom offset: {', '.join(offsets)}")
    return faults


def entry_faults(entry: dict, label: str) -> list[str]:
    faults: list[str] = []
    rel = str(entry.get("path", "")).strip()
    if rel == "":
        faults.append(f"{label} entry has no path")
        return faults
    path = ROOT / rel
    if not path.exists():
        faults.append(f"registry names a missing {label}: {rel}")
    if str(entry.get("why", "")).strip() == "":
        faults.append(f"{label} {rel} gives no reason")
    if label == "surface" and str(entry.get("id", "")).strip() == "":
        faults.append(f"surface {rel} has no id")
    return faults


def registry_faults(registry: dict) -> list[str]:
    faults: list[str] = []
    surfaces = registry.get("surfaces", [])
    exemptions = registry.get("exemptions", [])
    if not surfaces:
        faults.append("the registry lists no surfaces")
    surface_paths = [str(entry.get("path", "")) for entry in surfaces]
    exemption_paths = [str(entry.get("path", "")) for entry in exemptions]
    for entry in surfaces:
        faults.extend(entry_faults(entry, "surface"))
    for entry in exemptions:
        faults.extend(entry_faults(entry, "exemption"))
    for rel in sorted(set(surface_paths) & set(exemption_paths)):
        faults.append(f"{rel}: listed as both a surface and an exemption")
    for label, paths in (("surface", surface_paths), ("exemption", exemption_paths)):
        seen: set[str] = set()
        for rel in paths:
            if rel in seen:
                faults.append(f"{rel}: listed twice as a {label}")
            seen.add(rel)
    surface_ids: list[str] = [str(entry.get("id", "")) for entry in surfaces]
    for sid in sorted({x for x in surface_ids if surface_ids.count(x) > 1}):
        faults.append(f"{sid}: surface id listed twice")
    for entry in surfaces:
        rel = str(entry.get("path", ""))
        path = ROOT / rel
        if path.exists():
            source = path.read_text(encoding="utf-8")
            for fault in surface_faults(source, registered=True, exempt=False):
                faults.append(f"{rel}: {fault}")
    return faults


def surface_scan_faults(registry: dict) -> list[str]:
    surfaces = {str(entry.get("path", "")) for entry in registry.get("surfaces", [])}
    exemptions = {str(entry.get("path", "")) for entry in registry.get("exemptions", [])}
    faults: list[str] = []
    for folder in SEARCH_DIRS:
        base = ROOT / folder
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.gd")):
            rel = path.relative_to(ROOT).as_posix()
            if rel in EXCLUDE_PATHS:
                continue
            source = path.read_text(encoding="utf-8")
            if not is_band_surface(source):
                continue
            registered = rel in surfaces
            exempt = rel in exemptions
            for fault in surface_faults(source, registered, exempt):
                faults.append(f"{rel}: {fault}")
    return faults


def self_test() -> int:
    clean = surface_faults(GOOD_SURFACE, registered=True, exempt=False)
    unregistered = surface_faults(BAD_UNREGISTERED, registered=False, exempt=False)
    no_helper = surface_faults(BAD_NO_HELPER, registered=True, exempt=False)
    local_const = surface_faults(BAD_LOCAL_CONST, registered=True, exempt=False)
    hard_offset = surface_faults(BAD_HARD_OFFSET, registered=True, exempt=False)
    exempt = surface_faults(BAD_EXEMPTION, registered=False, exempt=True)
    reasonless = entry_faults({"path": "scripts/ui/chrome_rhythm.gd", "why": ""},
        "exemption")
    no_reason_caught = any("gives no reason" in f for f in reasonless)
    ok = (
        not clean
        and bool(unregistered)
        and bool(no_helper)
        and bool(local_const)
        and bool(hard_offset)
        and not exempt
        and no_reason_caught
    )
    print(
        f"self-test: registered={'clean' if not clean else 'FLAGGED'} "
        f"unregistered={'caught' if unregistered else 'MISSED'} "
        f"no-helper={'caught' if no_helper else 'MISSED'} "
        f"local-const={'caught' if local_const else 'MISSED'} "
        f"hard-offset={'caught' if hard_offset else 'MISSED'} "
        f"exempt={'clean' if not exempt else 'FLAGGED'} "
        f"reasonless={'caught' if no_reason_caught else 'MISSED'}"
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
            print(f"bottom-band: {fault}", file=sys.stderr)
        return 1
    print(
        f"bottom-band: {len(registry.get('surfaces', []))} surfaces, "
        f"{len(registry.get('exemptions', []))} exemptions clean"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
