#!/usr/bin/env python3
"""Ban club/competition SVG and raw logo image assets from the repository.

Enforces the hard requirement that all club and competition logos are
code-drawn in GDScript — no `.svg` files, raster logo images, or raw SVG XML
strings may be committed under logo/crest/badge/emblem paths.

Run `--self-test` to prove the rules catch their banned samples.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

ASSET_EXTS = {".svg", ".png", ".webp", ".jpg", ".jpeg", ".ico", ".eps", ".pdf"}

BANNED_ASSET_DIR_TOKENS = (
    "logo",
    "logos",
    "crest",
    "crests",
    "badge",
    "badges",
    "emblem",
    "emblems",
    "clubs",
    "competitions",
)

CODE_LOGO_ROOTS = (
    "scripts/ui/logos/",
    "scripts/ui/logo_renderer.gd",
    "scripts/ui/logo_geometry.gd",
    "ui/components/vector_logo.gd",
)

RAW_SVG_PATTERNS = (
    re.compile(r"<svg\b", re.IGNORECASE),
    re.compile(r"http://www\.w3\.org/2000/svg", re.IGNORECASE),
    re.compile(r"\bload_svg_from_(?:string|buffer)\b"),
)


def is_banned_asset_path(rel: str) -> bool:
    p = Path(rel)
    if p.suffix.lower() not in ASSET_EXTS:
        return False
    parts = [part.lower() for part in p.parts]
    if not parts:
        return False
    if parts[0] in ("assets", "ui", "scripts", "scenes"):
        if len(parts) >= 3 and parts[0] == "assets" and parts[1] == "icons" and parts[2] in ("flags", "league"):
            return False
        if any(tok in parts[:-1] for tok in BANNED_ASSET_DIR_TOKENS):
            return True
        stem = p.stem.lower()
        if any(tok in stem for tok in ("club_logo", "comp_logo", "crest", "emblem")):
            return True
    return False


def scan_code_text(rel: str, text: str) -> list[str]:
    issues: list[str] = []
    for lineno, line in enumerate(text.splitlines(), start=1):
        for pat in RAW_SVG_PATTERNS:
            if pat.search(line):
                issues.append(
                    f"{rel}:{lineno}: raw SVG XML or SVG loader banned in code-drawn logo module"
                )
                break
    return issues


def scan_tree(root: Path) -> list[str]:
    failures: list[str] = []
    for sub in ("assets", "ui", "scripts", "scenes"):
        base = root / sub
        if not base.exists():
            continue
        for path in sorted(base.rglob("*")):
            if not path.is_file():
                continue
            rel = path.relative_to(root).as_posix()
            if is_banned_asset_path(rel):
                failures.append(
                    f"{rel}:1: club/competition logo image/SVG asset is banned (logos must be code-drawn)"
                )
            if path.suffix == ".gd" and any(rel.startswith(prefix) for prefix in CODE_LOGO_ROOTS):
                failures.extend(scan_code_text(rel, path.read_text(encoding="utf-8")))
    return failures


def self_test() -> int:
    bad_paths = [
        "assets/logos/arsenal.svg",
        "assets/clubs/eng_ars1.png",
        "assets/icons/crests/pl.svg",
        "scripts/ui/logos/mun.svg",
        "assets/ui/club_logo_ars.webp",
    ]
    good_paths = [
        "assets/icons/flags/gb-eng.svg",
        "assets/icons/league/trophy.svg",
        "icon.svg",
        "scripts/ui/logos/logo_registry.gd",
    ]
    problems: list[str] = []
    for rel in bad_paths:
        if not is_banned_asset_path(rel):
            problems.append(f"self-test FAIL: expected banned path {rel}")
    for rel in good_paths:
        if is_banned_asset_path(rel):
            problems.append(f"self-test FAIL: unexpected ban on allowed path {rel}")
    bad_code = 'var raw := "<svg viewBox=\\"0 0 10 10\\"></svg>"\nimg.load_svg_from_string(raw)\n'
    if len(scan_code_text("scripts/ui/logos/sample.gd", bad_code)) != 2:
        problems.append("self-test FAIL: raw SVG XML / loader sample was not caught")
    good_code = 'var pts := LogoGeometry.shield("modern")\n'
    if scan_code_text("scripts/ui/logos/sample.gd", good_code):
        problems.append("self-test FAIL: clean GDScript sample was falsely flagged")
    if problems:
        for p in problems:
            print(p, file=sys.stderr)
        return 1
    print("no-logo-assets-lint self-test OK.")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if args.self_test:
        return self_test()
    failures = scan_tree(ROOT)
    if failures:
        for msg in failures:
            print(msg, file=sys.stderr)
        return 1
    print("no-logo-assets-lint OK (zero SVG/raw logo assets; all logos code-drawn).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
