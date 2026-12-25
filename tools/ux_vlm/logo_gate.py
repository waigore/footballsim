#!/usr/bin/env python3
"""PR gate for `logo-vlm`: map logo diffs → club/comp IDs and grade >=80% similarity.

Exit 0 (no-op) when no code-drawn logo paths changed.
Exit 1 when any added/modified real-world club or competition logo is missing a
reference URL in `logo_references.yaml`, missing a Godot render, or scores
below 80% similarity against its real reference logo.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from check_logos import run_logos  # noqa: E402
from logo_refs import (  # noqa: E402
    DEFAULT_DB,
    DEFAULT_REFS,
    DEFAULT_RUBRIC,
    ROOT,
    load_references,
    load_seed_entities,
)

CORE_LOGO_RENDERER_PATHS = {
    "scripts/ui/vector_logo.gd",
    "scripts/ui/logo_renderer.gd",
    "scripts/ui/logo_geometry.gd",
}
INFRA_LOGO_PATHS = {
    "scripts/ui/logos/logo_registry.gd",
    "scripts/ui/logos/logo_fallback.gd",
}
QUOTED_TOKEN_RE = re.compile(r'"([A-Za-z0-9_-]{2,24})"')


def is_logo_recipe_path(path: str) -> bool:
    """True for bespoke club/competition recipe scripts under scripts/ui/logos/."""
    norm = path.replace("\\", "/").lstrip("./")
    if norm.endswith(".gd.uid"):
        norm = norm[: -len(".uid")]
    if not norm.startswith("scripts/ui/logos/") or not norm.endswith(".gd"):
        return False
    return norm not in INFRA_LOGO_PATHS


def is_logo_gate_path(path: str) -> bool:
    """True for any path that triggers the logo-vlm gate."""
    norm = path.replace("\\", "/").lstrip("./")
    if norm.endswith(".gd.uid"):
        norm = norm[: -len(".uid")]
    if norm in CORE_LOGO_RENDERER_PATHS:
        return True
    if norm.startswith("scripts/ui/logos/") and norm.endswith(".gd"):
        return True
    return norm == "tools/ux_vlm/logo_references.yaml"


def _changed_files(base_ref: str) -> list[str]:
    cmd = ["git", "diff", "--name-only", "--diff-filter=ACMR", f"{base_ref}...HEAD"]
    out = subprocess.check_output(cmd, text=True)
    return [line.strip() for line in out.splitlines() if line.strip()]


def extract_ids_from_script(
    script_path: Path,
    clubs: dict[str, dict],
    comps: dict[str, dict],
) -> list[str]:
    """Extract seed club/competition IDs authored in a GDScript logo recipe file."""
    if not script_path.is_file():
        return []
    text = script_path.read_text(encoding="utf-8")
    rel = script_path.as_posix().lower()
    prefer_comp = "/competitions/" in rel or "comp_logos" in rel or "competition_logos" in rel
    prefer_club = "/clubs/" in rel or "club_logos" in rel

    found: list[str] = []
    seen: set[str] = set()
    for token in QUOTED_TOKEN_RE.findall(text):
        in_club = token in clubs
        in_comp = token in comps
        if not in_club and not in_comp:
            continue
        if in_club and in_comp:
            kind = "comp" if prefer_comp and not prefer_club else "club"
        elif in_club:
            kind = "club"
        else:
            kind = "comp"
        key = f"{kind}:{token}"
        if key not in seen:
            seen.add(key)
            found.append(key)
    return found


def affected_logo_keys(
    changed_paths: list[str],
    *,
    root: Path = ROOT,
    db_path: Path = DEFAULT_DB,
    refs_path: Path = DEFAULT_REFS,
) -> list[str]:
    """Map changed git paths → sorted unique `club:<id>` / `comp:<id>` keys."""
    relevant = [p for p in changed_paths if is_logo_gate_path(p)]
    if not relevant:
        return []

    clubs, comps = load_seed_entities(db_path)
    keys: set[str] = set()

    recipe_paths = sorted(
        {
            (p[: -len(".uid")] if p.endswith(".gd.uid") else p)
            for p in relevant
            if is_logo_recipe_path(p)
        }
    )
    for rel in recipe_paths:
        for key in extract_ids_from_script(root / rel, clubs, comps):
            keys.add(key)

    touched_renderer = any(
        (p[: -len(".uid")] if p.endswith(".gd.uid") else p) in CORE_LOGO_RENDERER_PATHS
        for p in relevant
    )
    touched_refs = any(
        p.replace("\\", "/").lstrip("./") == "tools/ux_vlm/logo_references.yaml"
        for p in relevant
    )
    if touched_renderer or touched_refs:
        refs = load_references(refs_path)
        for key in refs:
            keys.add(key)

    # Filter synthetic stub clubs out of the capture/grading list up front.
    out: list[str] = []
    for key in sorted(keys):
        kind, eid = key.split(":", 1)
        if kind == "club" and clubs.get(eid, {}).get("synthetic"):
            continue
        out.append(key)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base",
        default="origin/main",
        help="Git base ref for the PR diff (default origin/main)",
    )
    parser.add_argument(
        "--shots-dir",
        type=Path,
        default=Path("shots/logo_vlm"),
        help="Directory of <kind>__<id>.png rendered by Godot",
    )
    parser.add_argument("--refs", type=Path, default=DEFAULT_REFS)
    parser.add_argument("--rubric", type=Path, default=DEFAULT_RUBRIC)
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    parser.add_argument("--cache-dir", type=Path, default=Path(".logo_vlm_cache"))
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--fail-file", type=Path)
    parser.add_argument(
        "--list-affected",
        action="store_true",
        help="Print affected logo keys (comma-separated) and exit",
    )
    args = parser.parse_args()

    changed = _changed_files(args.base)
    keys = affected_logo_keys(
        changed,
        root=ROOT,
        db_path=args.db,
        refs_path=args.refs,
    )
    if args.list_affected:
        print(",".join(keys))
        return 0

    if not keys:
        print("No bespoke logo definitions or renderer paths changed — logo-vlm no-op.")
        return 0

    print(f"Running logo-vlm similarity gate on {len(keys)} logo(s)…")
    return run_logos(
        keys,
        shots_dir=args.shots_dir,
        refs_path=args.refs,
        rubric_path=args.rubric,
        db_path=args.db,
        cache_dir=args.cache_dir,
        dry_run=args.dry_run,
        fail_file=args.fail_file,
    )


if __name__ == "__main__":
    raise SystemExit(main())
