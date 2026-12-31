#!/usr/bin/env python3
"""Rebuild a run's coverage from its own artifacts so every gap still reads as a gap.

Each `--parallel` run merges its workers in-process and ships `.gd-tools/coverage`.
On the first-tier full suite the tree measured 90.7% lines yet the shipped
`coverage.json` showed every statement point hit — files no suite can reach
included. A gate that cannot report a miss can never fail, so the 80% patch and
90% tier-2 numbers are decorative.

This tool re-derives the hits from every worker's saved `coverage.json` under
`.gd-tools/artifacts/<run>/<kind>/suite-NNNN.coverage.json`, using the run's own
`plan.json` to resolve each `file_id` back to its path, and unions them. A point
no worker reported keeps its zero. It fails closed on a `file_id` the plan does
not carry.

Usage:
    python tools/ci/coverage_shard_merge.py --self-test
    python tools/ci/coverage_shard_merge.py --run .gd-tools/artifacts/<run> --kind native
"""

from __future__ import annotations

import argparse
import json
import sys
import tempfile
from pathlib import Path

PLAN_NAME = "plan.json"
COVERAGE_NAME = "coverage.json"
COVERAGE_VERSION = 1


class CoverageMergeError(Exception):
    pass


def _read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def union_hits(plan: dict, reports: list[dict]) -> dict[int, dict[str, int]]:
    order = {entry["file_id"]: entry["path"] for entry in plan["files"]}
    canonical = {entry["path"]: entry["file_id"] for entry in plan["files"]}
    hits: dict[int, dict[str, int]] = {fid: {} for fid in canonical.values()}
    for report in reports:
        for record in report.get("files", []):
            path = order.get(record["file_id"])
            if path is None or path not in canonical:
                raise CoverageMergeError(
                    f"coverage names file_id {record['file_id']} that the plan does not carry"
                )
            target = hits[canonical[path]]
            for point_id, count in record.get("hits", {}).items():
                key = str(point_id)
                target[key] = int(target.get(key, 0)) + int(count)
    return hits


def merge_run(run_dir: Path, kind: str, fallback_plan: Path, output_dir: Path) -> dict:
    plan_path = run_dir / kind / PLAN_NAME
    if not plan_path.is_file():
        plan_path = fallback_plan
    if not plan_path.is_file():
        raise CoverageMergeError(f"no plan at {run_dir / kind / PLAN_NAME} or {fallback_plan}")
    plan = _read_json(plan_path)
    reports = [
        _read_json(path)
        for path in sorted((run_dir / kind).glob("suite-*.coverage.json"))
    ]
    hits = union_hits(plan, reports)
    merged = {
        "version": COVERAGE_VERSION,
        "generated_at": None,
        "files": [{"file_id": fid, "hits": hits[fid]} for fid in sorted(hits)],
    }
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / PLAN_NAME).write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
    (output_dir / COVERAGE_NAME).write_text(
        json.dumps(merged, indent=2) + "\n", encoding="utf-8")
    return merged


def summary(plan: dict, coverage: dict) -> tuple[int, int]:
    hits_by_id = {fc["file_id"]: fc["hits"] for fc in coverage["files"]}
    total = covered = 0
    for entry in plan["files"]:
        hits = hits_by_id.get(entry["file_id"], {})
        for point in entry["lines"]:
            total += 1
            covered += int(int(hits.get(str(point["id"]), 0)) > 0)
    return covered, total


def _sample(root: Path, reports: list[dict], paths: list[str]) -> Path:
    run = root / "run"
    native = run / "native"
    native.mkdir(parents=True, exist_ok=True)
    plan = {
        "version": 10,
        "files": [
            {
                "file_id": index,
                "path": path,
                "source_hash": f"sha256:{path}",
                "excluded_lines": [],
                "lines": [
                    {"line": 1, "id": 0, "type": "line"},
                    {"line": 2, "id": 1, "type": "branch"},
                ],
            }
            for index, path in enumerate(paths)
        ],
    }
    (native / PLAN_NAME).write_text(json.dumps(plan), encoding="utf-8")
    for index, hits in enumerate(reports):
        report = {
            "version": COVERAGE_VERSION,
            "generated_at": None,
            "files": [
                {"file_id": fid, "hits": {}}
                for fid in range(len(paths))
            ],
        }
        for fid, points in hits.items():
            report["files"][fid]["hits"] = points
        (native / f"suite-{index:04d}.coverage.json").write_text(
            json.dumps(report), encoding="utf-8")
    return run


def run_self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        run = _sample(root, [{0: {"0": 3}, 1: {}}], ["res://a.gd", "res://b.gd"])
        merged = merge_run(run, "native", run / "out" / PLAN_NAME, run / "out")
        plan = _read_json(run / "out" / PLAN_NAME)
        covered, total = summary(plan, merged)
        if (covered, total) != (1, 4):
            problems.append(
                f"self-test: an unreported half read as {covered}/{total} lines; "
                "the union must keep unreported points at zero"
            )
        run = _sample(root / "full", [{0: {"0": 1, "1": 1}}], ["res://a.gd"])
        merged = merge_run(run, "native", run / "out" / PLAN_NAME, run / "out")
        plan = _read_json(run / "out" / PLAN_NAME)
        covered, total = summary(plan, merged)
        if (covered, total) != (2, 2):
            problems.append(f"self-test: a fully reported plan read {covered}/{total}, expected 2/2")
        run = _sample(root / "split", [{0: {"0": 1}}, {1: {"1": 1}}], ["res://a.gd", "res://b.gd"])
        merged = merge_run(run, "native", run / "out" / PLAN_NAME, run / "out")
        plan = _read_json(run / "out" / PLAN_NAME)
        covered, _ = summary(plan, merged)
        if covered != 2:
            problems.append("self-test: two workers covering separate files lost a hit")
        stray = {"version": COVERAGE_VERSION, "files": [{"file_id": 7, "hits": {"0": 1}}]}
        try:
            union_hits({"files": [{"file_id": 0, "path": "res://a.gd"}]}, [stray])
        except CoverageMergeError:
            pass
        else:
            problems.append("self-test: a stray file_id was credited instead of refused")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: the union keeps gaps, joins workers and refuses stray ids")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", type=Path, help="one .gd-tools/artifacts/<run> folder")
    parser.add_argument("--kind", default="native", help="artifact kind (native or export)")
    parser.add_argument("--plan", type=Path,
                        help="legacy plan to fall back on when the run saved none (default: "
                             ".gd-tools/coverage/plan.json)")
    parser.add_argument("--output", type=Path, help="where to write plan.json + coverage.json")
    parser.add_argument("--self-test", action="store_true", help="prove the union keeps gaps")
    args = parser.parse_args(argv)
    if args.self_test:
        return run_self_test()
    if not args.run:
        parser.error("--run is required unless --self-test is given")
    try:
        fallback = args.plan or Path(".gd-tools") / "coverage" / PLAN_NAME
        merge_run(args.run, args.kind, fallback, args.output or (args.run / "coverage"))
    except CoverageMergeError as exc:
        print(f"coverage merge failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
