#!/usr/bin/env python3
"""PR gate: map UI diffs → screens, require ## UX screenshots, run check_screens.

Exit 0 (no-op) when no UI paths changed (or only support_paths).
Exit 1 when UI changed without complete screenshot links, unmapped scripts,
Evidence freshness fail, too many screens, or VLM fail.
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
    evidence_url_ok,
    is_ui_path,
    load_catalogue,
    parse_ux_screenshot_table,
    screens_for_paths,
    unmapped_changed_paths,
    verify_evidence_hashes,
)
from check_screens import MAX_PR_IMAGES, run_items  # noqa: E402


def _changed_files(base_ref: str) -> list[str]:
    cmd = ["git", "diff", "--name-only", "--diff-filter=ACMR", f"{base_ref}...HEAD"]
    out = subprocess.check_output(cmd, text=True)
    return [line.strip() for line in out.splitlines() if line.strip()]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base",
        default="origin/main",
        help="Git base ref for the PR diff (default origin/main)",
    )
    parser.add_argument(
        "--pr-body",
        help="PR body text, or @path / path to a file containing the body",
    )
    parser.add_argument("--rubrics", type=Path, default=DEFAULT_RUBRICS)
    parser.add_argument("--screens", type=Path, default=DEFAULT_SCREENS)
    parser.add_argument(
        "--shots-dir",
        type=Path,
        default=Path("shots/ux_vlm"),
        help="Live capture dir; Evidence URLs must SHA-256-match these PNGs",
    )
    parser.add_argument(
        "--skip-hash",
        action="store_true",
        help="Skip Evidence SHA-256 verify (local wiring only)",
    )
    parser.add_argument("--dry-run", action="store_true")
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

    body = ""
    if args.pr_body:
        raw = args.pr_body
        path = Path(raw[1:] if raw.startswith("@") else raw)
        if raw.startswith("@") or path.exists():
            body = path.read_text(encoding="utf-8")
        else:
            body = raw

    table = parse_ux_screenshot_table(body)
    missing: list[str] = []
    items: list[dict[str, str]] = []
    for screen in affected:
        sid = str(screen["id"])
        url = table.get(sid)
        if not url:
            missing.append(sid)
            continue
        shape_err = evidence_url_ok(sid, url, screens)
        if shape_err:
            print(f"ERROR: {shape_err}", file=sys.stderr)
            return 1
        local = args.shots_dir / f"{sid}.png"
        row = {"screen_id": sid, "image_url": url}
        if local.is_file():
            row["image_path"] = str(local)
        items.append(row)

    if missing:
        print(
            "ERROR: UI paths changed but the PR body is missing desktop wiki "
            "screenshot URLs for affected screens.\n"
            "Add a section:\n\n"
            "## UX screenshots\n"
            "| screen | url |\n"
            "|--------|-----|\n"
            "| <screen-id> | https://raw.githubusercontent.com/wiki/.../evidence/images/… |\n\n"
            f"Missing: {', '.join(missing)}",
            file=sys.stderr,
        )
        return 1

    if not args.skip_hash:
        hash_errors = verify_evidence_hashes(items, args.shots_dir)
        if hash_errors:
            print(
                "ERROR: Evidence SHA-256 verify failed:\n"
                + "\n".join(f"  - {e}" for e in hash_errors),
                file=sys.stderr,
            )
            return 1
        print(f"Evidence SHA-256 matched live captures for {len(items)} screen(s).")

    # Prefer grading the live local PNG when present; Evidence was already verified.
    grade_items: list[dict[str, str]] = []
    for item in items:
        if item.get("image_path"):
            grade_items.append(
                {
                    "screen_id": item["screen_id"],
                    "image_url": item["image_path"],
                    "image_path": item["image_path"],
                }
            )
        else:
            grade_items.append(
                {"screen_id": item["screen_id"], "image_url": item["image_url"]}
            )

    print(f"Running VLM check on {len(grade_items)} screen(s)…")
    return run_items(
        grade_items,
        rubrics,
        screens,
        dry_run=args.dry_run,
        fail_file=args.fail_file,
    )


if __name__ == "__main__":
    raise SystemExit(main())
