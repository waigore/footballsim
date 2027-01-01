#!/usr/bin/env python3
"""PR gate: map UI diffs → screens, require live PNGs, run check_screens.

Exit 0 (no-op) when no UI paths changed (or only support_paths).
Exit 1 when UI changed without complete live captures, unmapped scripts,
too many screens, or VLM fail.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from catalogue import (  # noqa: E402
    DEFAULT_RUBRICS,
    DEFAULT_SCREENS,
    assert_catalogue_complete,
    is_ui_path,
    load_catalogue,
    screens_for_paths,
    unmapped_changed_paths,
)
from check_screens import MAX_PR_IMAGES, run_items  # noqa: E402


def _changed_files(base_ref: str) -> list[str]:
    cmd = ["git", "diff", "--name-only", "--diff-filter=ACMR", f"{base_ref}...HEAD"]
    out = subprocess.check_output(cmd, text=True)
    return [line.strip() for line in out.splitlines() if line.strip()]


def live_png_errors(screen_ids: list[str], shots_dir: Path) -> list[str]:
    errors: list[str] = []
    for sid in screen_ids:
        path = shots_dir / f"{sid}.png"
        if not path.is_file():
            errors.append(f"{sid}: missing live capture {path}")
            continue
        if path.stat().st_size <= 0:
            errors.append(f"{sid}: empty live capture {path}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base",
        default="origin/main",
        help="Git base ref for the PR diff (default origin/main)",
    )
    parser.add_argument("--rubrics", type=Path, default=DEFAULT_RUBRICS)
    parser.add_argument("--screens", type=Path, default=DEFAULT_SCREENS)
    parser.add_argument(
        "--shots-dir",
        type=Path,
        default=Path("shots/ux_vlm"),
        help="Live capture dir; each affected screen needs a non-empty PNG",
    )
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--deterministic-only", action="store_true",
                        help="Validate catalogue completeness and affected mapping without calling live VLM.")
    parser.add_argument("--fail-file", type=Path)
    parser.add_argument(
        "--list-affected",
        action="store_true",
        help="Print affected screen ids (comma-separated) and exit",
    )
    args = parser.parse_args()

    rubrics, screens, shared, support = load_catalogue(args.rubrics, args.screens)
    try:
        assert_catalogue_complete(screens, support)
    except ValueError as exc:
        print(f"ERROR: catalogue incomplete\n{exc}", file=sys.stderr)
        return 1

    changed = _changed_files(args.base)
    ui_changed = [p for p in changed if is_ui_path(p)]
    if not ui_changed:
        if not args.list_affected:
            print("No UI paths changed — ux-vlm no-op.")
        return 0

    orphan = unmapped_changed_paths(ui_changed, screens, shared, support)
    if orphan:
        print(
            "ERROR: UI paths changed that are not on any catalogue screen "
            "(and not support_paths):\n"
            + "\n".join(f"  - {p}" for p in orphan),
            file=sys.stderr,
        )
        return 1

    affected = screens_for_paths(ui_changed, screens, shared, support)
    if args.list_affected:
        print(",".join(str(s["id"]) for s in affected))
        return 0

    print(f"UI paths changed ({len(ui_changed)}):")
    for path in ui_changed:
        print(f"  - {path}")

    if not affected:
        print("Only support_paths / no gradeable screens — ux-vlm no-op.")
        return 0

    if len(affected) > MAX_PR_IMAGES:
        ids = ", ".join(str(s["id"]) for s in affected)
        print(
            f"ERROR: {len(affected)} affected screens exceeds max {MAX_PR_IMAGES}.\n"
            f"Split the PR. Affected: {ids}",
            file=sys.stderr,
        )
        return 1

    ids = [str(screen["id"]) for screen in affected]
    if args.deterministic_only:
        print(f"ux-vlm deterministic gate OK ({len(ids)} affected screen(s): {', '.join(ids)})")
        return 0
    png_errors = live_png_errors(ids, args.shots_dir)
    if png_errors:
        print(
            "ERROR: live self-grading needs a non-empty PNG for every affected screen:\n"
            + "\n".join(f"  - {e}" for e in png_errors),
            file=sys.stderr,
        )
        return 1

    grade_items = [
        {
            "screen_id": sid,
            "image_url": str(args.shots_dir / f"{sid}.png"),
            "image_path": str(args.shots_dir / f"{sid}.png"),
        }
        for sid in ids
    ]
    print(f"Running VLM check on {len(grade_items)} live screen(s)…")
    return run_items(
        grade_items,
        rubrics,
        screens,
        dry_run=args.dry_run,
        fail_file=args.fail_file,
    )


if __name__ == "__main__":
    raise SystemExit(main())
