#!/usr/bin/env python3
"""Shrink-only nightly baseline ratcheter for Tier 3.

Refreshes:
- `data/typography_allowlist.json` (only keeps strictly lower/removed entries)
- `tools/arch/test_purity_allowlist.json` (only removes fixed entries)
- `data/layout_scaling_allowlist.json` (only keeps strictly lower/removed entries)
- `tools/arch/query_ceilings.json` (if `--query-ceilings-candidate` is passed and strictly lower)
- `tools/ci/suite_durations.json` (if `--junit-dir` is passed)

Usage:
    python tools/ci/ratchet_baselines.py --json
    python tools/ci/ratchet_baselines.py --self-test
"""

from __future__ import annotations

import argparse
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TYPO_ALLOWLIST = "data/typography_allowlist.json"
PURITY_ALLOWLIST = "tools/arch/test_purity_allowlist.json"
SCALING_ALLOWLIST = "data/layout_scaling_allowlist.json"
SCALING_RULE_KEYS = ("fixed_height_with_scaled_text", "fixed_container_rect_height")
QUERY_CEILINGS = "tools/arch/query_ceilings.json"


def shrink_typography_dict(current: dict, scanned: dict[str, dict[str, int]]) -> tuple[dict, bool]:
    changed = False
    entries = current.get("entries")
    if not isinstance(entries, dict):
        return current, False
    new_entries: dict[str, dict[str, int]] = {}
    for path in sorted(entries):
        old_counts = entries[path]
        if not isinstance(old_counts, dict):
            continue
        cur_counts = scanned.get(path)
        if not cur_counts or sum(cur_counts.values()) == 0:
            changed = True
            continue
        updated: dict[str, int] = {}
        for k, old_v in old_counts.items():
            new_v = min(int(old_v), int(cur_counts.get(k, 0)))
            if new_v < int(old_v):
                changed = True
            updated[k] = new_v
        if sum(updated.values()) == 0:
            changed = True
            continue
        new_entries[path] = updated
    out = dict(current)
    out["entries"] = new_entries
    return out, changed


def shrink_scaling_dict(current: dict, scanned: dict[str, dict[str, int]]) -> tuple[dict, bool]:
    changed = False
    entries = current.get("entries")
    if not isinstance(entries, dict):
        return current, False
    new_entries: dict[str, dict] = {}
    for path in sorted(entries):
        old_entry = entries[path]
        if not isinstance(old_entry, dict):
            continue
        cur_counts = scanned.get(path)
        if not cur_counts or sum(int(cur_counts.get(k, 0)) for k in SCALING_RULE_KEYS) == 0:
            changed = True
            continue
        updated: dict = {}
        for key in SCALING_RULE_KEYS:
            old_v = int(old_entry.get(key, 0))
            new_v = min(old_v, int(cur_counts.get(key, 0)))
            if new_v < old_v:
                changed = True
            updated[key] = new_v
        if sum(updated[key] for key in SCALING_RULE_KEYS) == 0:
            changed = True
            continue
        updated["issue"] = int(old_entry.get("issue", 0))
        new_entries[path] = updated
    out = dict(current)
    out["entries"] = new_entries
    return out, changed


def shrink_purity_list(existing: list[str], current_needed: set[str]) -> tuple[list[str], bool]:
    shrunk = sorted(item for item in existing if item in current_needed)
    return shrunk, len(shrunk) < len(existing)


def shrink_query_ceilings(existing: dict[str, int], candidate: dict[str, int]) -> tuple[dict[str, int], bool]:
    out = dict(existing)
    changed = False
    for surface, val in sorted(candidate.items()):
        if surface not in out:
            out[surface] = int(val)
            changed = True
        elif int(val) < int(out[surface]):
            out[surface] = int(val)
            changed = True
    return dict(sorted(out.items())), changed


def ratchet_all(
    root: Path,
    query_candidate_path: Path | None = None,
) -> list[str]:
    changed_files: list[str] = []

    # 1. Typography allowlist (shrink-only)
    typo_path = root / TYPO_ALLOWLIST
    if typo_path.is_file():
        lint_dir = str(root / "tools" / "lint")
        if lint_dir not in sys.path:
            sys.path.insert(0, lint_dir)
        try:
            import lint_typography  # type: ignore
            files = lint_typography.read_tree()
            scanned, _theme_fails = lint_typography.scan_files(files)
            current = json.loads(typo_path.read_text(encoding="utf-8"))
            updated, dirty = shrink_typography_dict(current, scanned)
            if dirty:
                typo_path.write_text(
                    lint_typography.format_allowlist(
                        updated["entries"],
                        list(updated.get("runtime_screens") or []),
                    ),
                    encoding="utf-8",
                )
                changed_files.append(TYPO_ALLOWLIST)
        except Exception as exc:
            print(f"ratchet: typography skipped ({exc})", file=sys.stderr)

    # 2. Test purity allowlist (shrink-only)
    purity_path = root / PURITY_ALLOWLIST
    if purity_path.is_file():
        ci_dir = str(root / "tools" / "ci")
        if ci_dir not in sys.path:
            sys.path.insert(0, ci_dir)
        try:
            import dep_graph  # type: ignore
            import lint_test_purity  # type: ignore
            graph = dep_graph.build_graph()
            pure_sim, pure_suites, db_suites = lint_test_purity.classify_modules(graph)
            rev = graph["reverse"]
            needed = {
                s for s in pure_sim
                if (direct := [d for d in rev.get(s, ()) if d in pure_suites or d in db_suites])
                and not any(d in pure_suites for d in direct)
            }
            payload = json.loads(purity_path.read_text(encoding="utf-8"))
            shrunk, dirty = shrink_purity_list(list(payload.get("pure_sim_db_only") or []), needed)
            if dirty:
                payload["pure_sim_db_only"] = shrunk
                purity_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
                changed_files.append(PURITY_ALLOWLIST)
        except Exception as exc:
            print(f"ratchet: test_purity skipped ({exc})", file=sys.stderr)

    # 4. Query ceilings (strictly lower or new surface)
    qc_path = root / QUERY_CEILINGS
    if query_candidate_path and query_candidate_path.is_file() and qc_path.is_file():
        try:
            cur = json.loads(qc_path.read_text(encoding="utf-8"))
            cand = json.loads(query_candidate_path.read_text(encoding="utf-8"))
            updated_s, dirty = shrink_query_ceilings(
                {str(k): int(v) for k, v in (cur.get("surfaces") or {}).items()},
                {str(k): int(v) for k, v in (cand.get("surfaces") or {}).items()},
            )
            if dirty:
                cur["surfaces"] = updated_s
                qc_path.write_text(json.dumps(cur, indent=2) + "\n", encoding="utf-8")
                changed_files.append(QUERY_CEILINGS)
        except Exception as exc:
            print(f"ratchet: query_ceilings skipped ({exc})", file=sys.stderr)

    # 3. Layout scaling allowlist (shrink-only)
    scaling_path = root / SCALING_ALLOWLIST
    if scaling_path.is_file():
        lint_dir = str(root / "tools" / "lint")
        if lint_dir not in sys.path:
            sys.path.insert(0, lint_dir)
        try:
            import lint_layout_scaling  # type: ignore
            files = lint_layout_scaling.read_tree()
            scanned = lint_layout_scaling.scan_files(files)
            current = json.loads(scaling_path.read_text(encoding="utf-8"))
            updated, dirty = shrink_scaling_dict(current, scanned)
            if dirty:
                scaling_path.write_text(
                    lint_layout_scaling.format_allowlist_entries(updated["entries"]),
                    encoding="utf-8",
                )
                changed_files.append(SCALING_ALLOWLIST)
        except Exception as exc:
            print(f"ratchet: layout_scaling skipped ({exc})", file=sys.stderr)

    return changed_files


def self_test() -> int:
    problems: list[str] = []
    cur = {
        "version": 1,
        "entries": {
            "a.gd": {"raw_size": 5, "bypass": 0, "unknown_role": 0, "scene_size": 0},
            "b.gd": {"raw_size": 2, "bypass": 0, "unknown_role": 0, "scene_size": 0},
        },
        "runtime_screens": [],
    }
    scanned = {
        "a.gd": {"raw_size": 3, "bypass": 0, "unknown_role": 0, "scene_size": 0},
        "c.gd": {"raw_size": 9, "bypass": 0, "unknown_role": 0, "scene_size": 0},
    }
    out, dirty = shrink_typography_dict(cur, scanned)
    if not dirty or list(out["entries"]) != ["a.gd"] or out["entries"]["a.gd"]["raw_size"] != 3:
        problems.append(f"typography shrink wrong: {out} dirty={dirty}")

    shrunk, pdirty = shrink_purity_list(["a.gd", "b.gd"], {"b.gd", "new.gd"})
    if not pdirty or shrunk != ["b.gd"]:
        problems.append(f"purity shrink wrong: {shrunk} dirty={pdirty}")

    scaling_cur = {
        "version": 1,
        "entries": {
            "scripts/ui/a.gd": {
                "fixed_height_with_scaled_text": 1,
                "fixed_container_rect_height": 4,
                "issue": 3163,
            },
            "scripts/ui/gone.gd": {
                "fixed_height_with_scaled_text": 1,
                "fixed_container_rect_height": 0,
                "issue": 3163,
            },
        },
    }
    scaling_scanned = {
        "scripts/ui/a.gd": {"fixed_height_with_scaled_text": 0, "fixed_container_rect_height": 2},
        "scripts/ui/new.gd": {"fixed_height_with_scaled_text": 3, "fixed_container_rect_height": 0},
    }
    scaling_out, sdirty = shrink_scaling_dict(scaling_cur, scaling_scanned)
    if not sdirty or list(scaling_out["entries"]) != ["scripts/ui/a.gd"]:
        problems.append(f"scaling shrink wrong: {scaling_out} dirty={sdirty}")
    elif scaling_out["entries"]["scripts/ui/a.gd"] != {
        "fixed_height_with_scaled_text": 0,
        "fixed_container_rect_height": 2,
        "issue": 3163,
    }:
        problems.append(f"scaling shrink counts wrong: {scaling_out['entries']}")

    qc, qdirty = shrink_query_ceilings({"hub": 10, "table": 5}, {"hub": 7, "table": 9, "cups": 4})
    if not qdirty or qc != {"cups": 4, "hub": 7, "table": 5}:
        problems.append(f"query ceiling shrink wrong: {qc} dirty={qdirty}")

    if problems:
        print("ratchet-baselines self-test FAILED:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("ratchet-baselines self-test OK (strictly shrink-only typography, purity, scaling, ceilings).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--query-ceilings-candidate", default="")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    cand = Path(args.query_ceilings_candidate) if args.query_ceilings_candidate else None
    changed = ratchet_all(ROOT, cand)
    if args.json:
        print(json.dumps({"changed": changed}))
    else:
        print(f"ratchet-baselines: {len(changed)} file(s) updated: {', '.join(changed) or 'none'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
