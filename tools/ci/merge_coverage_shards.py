#!/usr/bin/env python3
"""Merge tier-2 shard coverage by file path, not by shard-local file_id.

`gd-tools coverage merge` sums hit counts per `file_id`, assuming every
shard wrote the same plan. It does not: gd-tools assigns `file_id` values
in `os.walk` order, which differs per runner, so the same path gets a
different `file_id` on each shard. Merging those by `file_id` credits one
file's hits to another and the gate reads low (e.g. 88.2% instead of the
true 90.6%), failing a green tree at random.

This tool remaps every shard's hits onto one canonical plan keyed by path,
then writes a `plan.json` + `coverage.json` pair that
`gd-tools coverage show --min N` can read.

Usage:
    python tools/ci/merge_coverage_shards.py --shards DIR --output DIR
    python tools/ci/merge_coverage_shards.py --self-test
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import tempfile
from pathlib import Path

PLAN_VERSION = 10
COVERAGE_VERSION = 1


class ShardMergeError(Exception):
    pass


def _read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def _file_content(entry: dict) -> dict:
    return {k: v for k, v in entry.items() if k != "file_id"}


def _shard_dir(path: Path) -> Path | None:
    for root in (path, path / "coverage"):
        if (root / "plan.json").is_file() and (root / "coverage.json").is_file():
            return root
    return None


def find_shards(shards_dir: Path, exclude: set[str] | None = None) -> list[Path]:
    if not shards_dir.is_dir():
        raise ShardMergeError(f"shards directory not found: {shards_dir}")
    skip = exclude or set()
    shards: list[Path] = []
    for child in sorted(shards_dir.iterdir()):
        if child.name in skip or not child.is_dir():
            continue
        root = _shard_dir(child)
        if root is not None:
            shards.append(root)
    if not shards:
        raise ShardMergeError(f"no shard plan.json + coverage.json under {shards_dir}")
    return shards


def canonical_plan(shards: list[Path]) -> tuple[dict, dict[str, int]]:
    """Build one canonical plan and a path -> file_id map.

    A path's plan entry must be identical on every shard (only `file_id`
    differs); a real mismatch means the shards instrumented different
    source, so refuse rather than silently average.
    """
    by_path: dict[str, dict] = {}
    for shard in shards:
        plan = _read_json(shard / "plan.json")
        if plan.get("version") != PLAN_VERSION:
            raise ShardMergeError(
                f"{shard}/plan.json: plan version {plan.get('version')} != {PLAN_VERSION}"
            )
        for entry in plan["files"]:
            path = entry["path"]
            if path not in by_path:
                by_path[path] = entry
            elif _file_content(by_path[path]) != _file_content(entry):
                raise ShardMergeError(
                    f"{path}: plan differs across shards (instrumented source changed)"
                )
    files: list[dict] = []
    path_to_id: dict[str, int] = {}
    for file_id, path in enumerate(sorted(by_path)):
        entry = dict(by_path[path])
        entry["file_id"] = file_id
        files.append(entry)
        path_to_id[path] = file_id
    plan = {
        "version": PLAN_VERSION,
        "generated_by": "merge_coverage_shards",
        "files": files,
    }
    return plan, path_to_id


def merge(shards_dir: Path, output_dir: Path) -> dict:
    shards = find_shards(shards_dir)
    plan, path_to_id = canonical_plan(shards)
    merged: dict[int, dict[str, int]] = {fid: {} for fid in path_to_id.values()}
    omitted: dict[str, dict] = {}
    for shard in shards:
        shard_plan = _read_json(shard / "plan.json")
        shard_id_to_path = {f["file_id"]: f["path"] for f in shard_plan["files"]}
        coverage = _read_json(shard / "coverage.json")
        if coverage.get("version") != COVERAGE_VERSION:
            raise ShardMergeError(
                f"{shard}/coverage.json: version {coverage.get('version')} != {COVERAGE_VERSION}"
            )
        for fc in coverage["files"]:
            path = shard_id_to_path.get(fc["file_id"])
            if path is None or path not in path_to_id:
                raise ShardMergeError(
                    f"{shard}/coverage.json: file_id {fc['file_id']} missing from plan"
                )
            target = merged[path_to_id[path]]
            for point_id, count in fc["hits"].items():
                target[point_id] = target.get(point_id, 0) + count
        for om in coverage.get("omitted", []):
            path = shard_id_to_path.get(om["file_id"], om.get("path"))
            if path is not None:
                omitted[path] = {
                    "file_id": path_to_id.get(path, om["file_id"]),
                    "path": path,
                    "reason": om["reason"],
                    "fix": om.get("fix", ""),
                }
    merged_cov = {
        "version": COVERAGE_VERSION,
        "generated_at": None,
        "files": [
            {"file_id": fid, "hits": merged[fid]} for fid in sorted(merged)
        ],
    }
    if omitted:
        merged_cov["omitted"] = [omitted[p] for p in sorted(omitted)]
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "plan.json").write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
    (output_dir / "coverage.json").write_text(
        json.dumps(merged_cov, indent=2) + "\n", encoding="utf-8"
    )
    return merged_cov


def _summary(plan: dict, coverage: dict) -> tuple[int, int, int, int]:
    hits_by_id = {fc["file_id"]: fc["hits"] for fc in coverage["files"]}
    lines = hit_lines = branches = hit_branches = 0
    for entry in plan["files"]:
        hits = hits_by_id.get(entry["file_id"], {})
        for point in entry["lines"]:
            got = hits.get(str(point["id"]), 0) > 0
            lines += 1
            hit_lines += int(got)
            if point["type"] == "branch":
                branches += 1
                hit_branches += int(got)
    return lines, hit_lines, branches, hit_branches


def _write_shard(root: Path, name: str, entries: list[tuple[str, int]], hits: dict[str, list[int]]) -> None:
    shard = root / name
    shard.mkdir(parents=True)
    # Point ids belong to a path (stable across shards), not to a file_id.
    point_ids = {"res://a.gd": [0, 1], "res://b.gd": [5, 6]}
    plan = {
        "version": PLAN_VERSION,
        "generated_by": "self-test",
        "files": [
            {
                "file_id": file_id,
                "path": path,
                "source_hash": f"sha256:{path}",
                "excluded_lines": [],
                "lines": [
                    {"line": 1, "id": point_ids[path][0], "type": "line", "branch_type": None, "operand_span": None},
                    {"line": 2, "id": point_ids[path][1], "type": "line", "branch_type": None, "operand_span": None},
                ],
            }
            for path, file_id in entries
        ],
    }
    coverage = {
        "version": COVERAGE_VERSION,
        "generated_at": None,
        "files": [
            {
                "file_id": file_id,
                "hits": {str(pid): 1 for pid in hits.get(path, [])},
            }
            for path, file_id in entries
        ],
    }
    (shard / "plan.json").write_text(json.dumps(plan), encoding="utf-8")
    (shard / "coverage.json").write_text(json.dumps(coverage), encoding="utf-8")


def _naive_id_merge(shards: list[Path], canonical: dict) -> tuple[int, int]:
    """Reproduce gd-tools' merge-by-file_id against the shard-1 plan."""
    by_id: dict[int, dict[str, int]] = {}
    for shard in shards:
        for fc in _read_json(shard / "coverage.json")["files"]:
            target = by_id.setdefault(fc["file_id"], {})
            for point_id, count in fc["hits"].items():
                target[point_id] = target.get(point_id, 0) + count
    lines = hit = 0
    for entry in canonical["files"]:
        hits = by_id.get(entry["file_id"], {})
        for point in entry["lines"]:
            lines += 1
            hit += int(hits.get(str(point["id"]), 0) > 0)
    return hit, lines


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        a, b = "res://a.gd", "res://b.gd"
        # Two files with swapped file_ids: a=0,b=1 on s1 and b=0,a=1 on s2.
        # s1 covers a (point ids 0,1); s2 covers b (point ids 5,6). The true
        # answer is 4 of 4 points hit.
        _write_shard(root, "s1", [(a, 0), (b, 1)], {a: [0, 1], b: []})
        _write_shard(root, "s2", [(b, 0), (a, 1)], {a: [], b: [5, 6]})
        out = root / "out"
        merge(root, out)
        plan = _read_json(out / "plan.json")
        coverage = _read_json(out / "coverage.json")
        lines, hit, branches, hit_b = _summary(plan, coverage)
        if (hit, lines) != (4, 4) or (hit_b, branches) != (0, 0):
            problems.append(f"self-test: path merge gave {hit}/{lines} lines, expected 4/4")
        naive_hit, naive_lines = _naive_id_merge(find_shards(root, exclude={out.name}), plan)
        if (naive_hit, naive_lines) != (2, 4):
            problems.append(
                f"self-test: naive file_id merge gave {naive_hit}/{naive_lines}, "
                "expected the 2/4 undercount it must produce"
            )
        if hit <= naive_hit:
            problems.append("self-test: path merge did not beat the file_id collision")
        nested = root / "nested-shards"
        _write_shard(nested, "tier2-coverage-9", [(a, 0), (b, 1)], {a: [0, 1], b: []})
        inner = nested / "tier2-coverage-9"
        wrapped = inner / "coverage"
        wrapped.mkdir()
        for name in ("plan.json", "coverage.json"):
            shutil.move(str(inner / name), str(wrapped / name))
        if len(find_shards(nested)) != 1:
            problems.append("self-test: nested coverage artifact layout not found")
        site_plan = {
            "version": PLAN_VERSION,
            "files": [{
                "file_id": 0,
                "path": "res://site.gd",
                "lines": [
                    {"line": 1, "id": 0, "type": "statement"},
                    {"line": 1, "id": 1, "type": "site"},
                    {"line": 1, "id": 2, "type": "branch"},
                ],
            }],
        }
        site_cov = {
            "version": COVERAGE_VERSION,
            "files": [{"file_id": 0, "hits": {"0": 1, "1": 1, "2": 0}}],
        }
        lines, hit, branches, hit_b = _summary(site_plan, site_cov)
        if (lines, hit, branches, hit_b) != (3, 2, 1, 0):
            problems.append(
                f"self-test: site point counted as {branches} branches / {hit} hits, "
                "expected 1 branch and 2 hits"
            )
        stale = root / "stale"
        _write_shard(stale, "s1", [(a, 0), (b, 1)], {a: [0, 1], b: []})
        stale_plan = _read_json(stale / "s1" / "plan.json")
        stale_plan["version"] = 9
        (stale / "s1" / "plan.json").write_text(json.dumps(stale_plan), encoding="utf-8")
        try:
            merge(stale, stale / "out")
        except ShardMergeError:
            pass
        else:
            problems.append("self-test: plan version 9 was merged instead of refused")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: path merge recovers 4/4 where the file_id merge undercounts to 2/4")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shards", type=Path, help="directory of per-shard subdirs")
    parser.add_argument("--output", type=Path, help="directory for merged plan + coverage")
    parser.add_argument("--self-test", action="store_true", help="prove the merge is path-aware")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    if not args.shards or not args.output:
        parser.error("--shards and --output are required unless --self-test is given")
    try:
        merged = merge(args.shards, args.output)
    except ShardMergeError as exc:
        print(f"merge-coverage-shards: {exc}", file=sys.stderr)
        return 1
    print(f"merged {len(merged['files'])} files by path into {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
