#!/usr/bin/env python3
"""Run native GdToolsTest suites in batched Godot processes with diff-scoped coverage.

On PRs (`--coverage-mode diff`), builds a coverage plan containing ONLY the
production `.gd` files added/modified relative to `--base` (excluding files
listed in `--deferred-files`), instead of re-instrumenting all 1,350+ scripts
in every Godot process.

Pure/stateless suites (zero transitive dependency on DB, save, or UI scenes)
are packed into multi-suite manifests and run together inside one Godot process
at `--parallel-pure` concurrency. Stateful/DB/UI suites run isolated (1 suite
per Godot process) at `--parallel-db` concurrency to avoid SQLite thrashing.

Usage:
    python tools/ci/run_batched_tests.py --base origin/main --coverage-mode diff \
      --suites tests/test_a.gd tests/test_b.gd
    python tools/ci/run_batched_tests.py --self-test
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import uuid
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path, PurePosixPath
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
RUNNER_SCRIPT = "res://addons/gd-tools-test/gd_tools_test_runner.gd"
TIMEOUT_EXIT_CODE = 124
DEFAULT_PLAN_VERSION = 10
DEFAULT_COVERAGE_VERSION = 1
DEFAULT_PROD_PREFIXES = ("scripts/", "scenes/", "ui/", "autoload/")
STATEFUL_ROOTS = frozenset({
    "scripts/data/pl_db.gd",
    "scripts/data/league_save.gd",
    "scripts/data/pl_repository.gd",
    "tests/support/season_mint.gd",
    "tests/support/market_sandbox.gd",
    "tests/support/scratch.gd",
})
STATEFUL_PREFIXES = ("scenes/", "ui/")


def _maybe_reexec_with_gd_tools_python() -> None:
    """Re-exec with the pinned `gd-tools` venv Python if the active one is stale."""
    if os.environ.get("_RUN_BATCHED_REEXEC") == "1":
        return
    try:
        from gd_tools.coverage import plan_generator  # type: ignore
        if int(getattr(plan_generator, "PLAN_VERSION", 0)) >= DEFAULT_PLAN_VERSION:
            return
    except Exception:
        pass
    exe = shutil.which("gd-tools")
    if not exe:
        return
    try:
        first_line = Path(exe).read_text(encoding="utf-8", errors="ignore").splitlines()[0]
    except (OSError, IndexError):
        return
    if not first_line.startswith("#!"):
        return
    py = first_line[2:].strip().split()[0]
    if not py or not Path(py).is_file():
        return
    if Path(py).resolve() == Path(sys.executable).resolve():
        return
    env = os.environ.copy()
    env["_RUN_BATCHED_REEXEC"] = "1"
    os.execve(py, [py, *sys.argv], env)


def _read_toml_coverage_config(project_root: Path) -> tuple[list[str], list[str]]:
    cfg_path = project_root / "gd-tools.toml"
    excludes = ["addons", ".godot", ".gd-tools", ".git", "tools", "playtests"]
    test_dirs = ["test", "tests"]
    if not cfg_path.is_file():
        return excludes, test_dirs
    try:
        import tomllib
        data = tomllib.loads(cfg_path.read_text(encoding="utf-8"))
    except Exception:
        return excludes, test_dirs
    cov = data.get("coverage") or {}
    if isinstance(cov.get("exclude"), list):
        excludes = [str(x) for x in cov["exclude"]]
    if isinstance(cov.get("test_dirs"), list):
        test_dirs = [str(x) for x in cov["test_dirs"]]
    return excludes, test_dirs


def _is_covered_production_gd(
    rel_path: str, excludes: list[str], test_dirs: list[str]
) -> bool:
    norm = rel_path.replace("\\", "/").removeprefix("./")
    if not norm.endswith(".gd"):
        return False
    if not any(norm.startswith(p) for p in DEFAULT_PROD_PREFIXES):
        return False
    parts = PurePosixPath(norm).parts
    if any(ex in parts for ex in excludes):
        return False
    if any(td in parts for td in test_dirs):
        return False
    return True


def load_deferred_files(path: Path | None) -> set[str]:
    if path is None or not path.is_file():
        return set()
    out: set[str] = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        item = line.strip().replace("\\", "/").removeprefix("./")
        if item and not item.startswith("#"):
            out.add(item)
    return out


def collect_diff_production_files(
    project_root: Path, base_ref: str, deferred: set[str] | None = None
) -> list[str]:
    excludes, test_dirs = _read_toml_coverage_config(project_root)
    skip = deferred or set()
    changed: set[str] = set()
    try:
        out = subprocess.check_output(
            ["git", "diff", "--name-only", "--diff-filter=ACM", f"{base_ref}...HEAD"],
            cwd=project_root,
            text=True,
            stderr=subprocess.DEVNULL,
        )
        for line in out.splitlines():
            p = line.strip().replace("\\", "/")
            if p:
                changed.add(p)
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass
    selected: list[str] = []
    for p in sorted(changed):
        if p in skip:
            continue
        if not _is_covered_production_gd(p, excludes, test_dirs):
            continue
        if (project_root / p).is_file():
            selected.append(p)
    return selected


def build_diff_plan_data(project_root: Path, rel_paths: list[str]) -> dict[str, Any]:
    """Build a gd-tools schema-compatible coverage plan for only `rel_paths`."""
    from gd_tools.coverage import plan_generator  # type: ignore
    from lark.exceptions import LarkError  # type: ignore

    plan_version = int(getattr(plan_generator, "PLAN_VERSION", DEFAULT_PLAN_VERSION))
    files: list[dict[str, Any]] = []
    next_id = 0
    for rel in sorted(rel_paths):
        abs_path = project_root / rel
        if not abs_path.is_file():
            continue
        source = abs_path.read_text(encoding="utf-8")
        source_hash = "sha256:" + hashlib.sha256(source.encode("utf-8")).hexdigest()
        try:
            tree = plan_generator.parse_gdscript(source)
            excluded, _warnings = plan_generator.find_excluded_lines(source)
            visitor = plan_generator.CoverageVisitor(
                excluded_lines=set(excluded), source=source
            )
            visitor.visit(tree)
        except LarkError:
            print(f"Warning: skipping '{rel}' — syntax error prevents coverage plan", file=sys.stderr)
            continue
        if not visitor.points:
            continue
        entry: dict[str, Any] = {
            "file_id": next_id,
            "path": "res://" + rel.replace("\\", "/"),
            "source_hash": source_hash,
            "excluded_lines": list(excluded),
            "lines": [
                {
                    "line": lp.line,
                    "id": lp.id,
                    "type": lp.type,
                    "branch_type": lp.branch_type,
                    "operand_span": list(lp.operand_span) if lp.operand_span else None,
                }
                for lp in visitor.points
            ],
        }
        if getattr(visitor, "warning_ignores", None):
            entry["warning_ignores"] = visitor.warning_ignores
        files.append(entry)
        next_id += 1
    return {
        "version": plan_version,
        "generated_by": "run_batched_tests",
        "files": files,
    }


def write_empty_coverage_pair(out_dir: Path, plan_version: int = DEFAULT_PLAN_VERSION) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "plan.json").write_text(
        json.dumps({"version": plan_version, "generated_by": "run_batched_tests", "files": []}, indent=2),
        encoding="utf-8",
    )
    (out_dir / "coverage.json").write_text(
        json.dumps({"version": DEFAULT_COVERAGE_VERSION, "files": []}, indent=2),
        encoding="utf-8",
    )


def prepare_coverage_plan(
    project_root: Path,
    mode: str,
    base_ref: str,
    out_dir: Path,
    deferred: set[str],
) -> tuple[Path | None, int]:
    """Return `(plan_path, target_file_count)`. `None` disables instrumentation."""
    out_dir.mkdir(parents=True, exist_ok=True)
    plan_path = out_dir / "plan.json"
    if mode == "none":
        return None, 0
    if mode == "full":
        from gd_tools.coverage import plan_generator  # type: ignore
        excludes, test_dirs = _read_toml_coverage_config(project_root)
        plan, _status = plan_generator.generate_plan_cached(
            str(project_root),
            exclude_dirs=excludes,
            test_dirs=test_dirs,
            cache_path=str(plan_path),
            use_cache=True,
        )
        plan_generator.write_plan_json(plan, str(plan_path))
        return plan_path, len(plan.files)
    # mode == "diff"
    rel_paths = collect_diff_production_files(project_root, base_ref, deferred)
    if not rel_paths:
        write_empty_coverage_pair(out_dir)
        return None, 0
    data = build_diff_plan_data(project_root, rel_paths)
    plan_path.write_text(json.dumps(data, indent=2), encoding="utf-8")
    if not data["files"]:
        (out_dir / "coverage.json").write_text(
            json.dumps({"version": DEFAULT_COVERAGE_VERSION, "files": []}, indent=2),
            encoding="utf-8",
        )
        return None, 0
    return plan_path, len(data["files"])


def is_stateful_suite(suite_rel: str, forward_graph: dict[str, set[str]]) -> bool:
    seen: set[str] = set()
    stack = [suite_rel]
    while stack:
        cur = stack.pop()
        if cur in seen:
            continue
        seen.add(cur)
        if cur in STATEFUL_ROOTS or any(cur.startswith(p) for p in STATEFUL_PREFIXES):
            return True
        if cur != suite_rel and cur.startswith("scripts/data/"):
            return True
        for nxt in forward_graph.get(cur, ()):
            if nxt not in seen:
                stack.append(nxt)
    return False


def partition_suites(
    suites: list[str],
    forward_graph: dict[str, set[str]],
    batch_size: int = 16,
) -> tuple[list[list[str]], list[list[str]]]:
    pure: list[str] = []
    stateful: list[str] = []
    for s in sorted(dict.fromkeys(s.replace("\\", "/").removeprefix("res://") for s in suites)):
        if is_stateful_suite(s, forward_graph):
            stateful.append(s)
        else:
            pure.append(s)
    size = max(1, batch_size)
    pure_batches = [pure[i : i + size] for i in range(0, len(pure), size)]
    stateful_batches = [[s] for s in stateful]
    return pure_batches, stateful_batches


def _kill_process_tree(pid: int) -> None:
    try:
        os.killpg(os.getpgid(pid), signal.SIGKILL)
    except OSError:
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass


def _merge_coverage_json_files(paths: list[Path], out_path: Path) -> None:
    hits_by_file: dict[int, dict[str, int]] = {}
    for p in paths:
        if not p.is_file():
            continue
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        for entry in data.get("files") or []:
            fid = int(entry.get("file_id", -1))
            if fid < 0:
                continue
            bucket = hits_by_file.setdefault(fid, {})
            for lid, count in (entry.get("hits") or {}).items():
                key = str(lid)
                bucket[key] = bucket.get(key, 0) + int(count)
    merged = {
        "version": DEFAULT_COVERAGE_VERSION,
        "files": [
            {"file_id": fid, "hits": hits_by_file[fid]}
            for fid in sorted(hits_by_file)
        ],
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(merged, indent=2), encoding="utf-8")


def _write_junit_xml(path: Path, tests: list[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    root = ET.Element("testsuites")
    by_suite: dict[str, list[dict[str, Any]]] = {}
    for t in tests:
        by_suite.setdefault(str(t.get("suite", "unknown")), []).append(t)
    for suite_name in sorted(by_suite):
        items = by_suite[suite_name]
        failures = sum(1 for i in items if i.get("status") in ("failed", "timeout"))
        errors = sum(1 for i in items if i.get("status") in ("error", "crashed"))
        skipped = sum(1 for i in items if i.get("status") == "skipped")
        dur = sum(float(i.get("duration_seconds", 0.0)) for i in items)
        ts = ET.SubElement(
            root,
            "testsuite",
            {
                "name": suite_name,
                "tests": str(len(items)),
                "failures": str(failures),
                "errors": str(errors),
                "skipped": str(skipped),
                "time": f"{dur:.3f}",
            },
        )
        for i in items:
            tc = ET.SubElement(
                ts,
                "testcase",
                {
                    "classname": suite_name,
                    "name": str(i.get("name", "unknown")),
                    "time": f"{float(i.get('duration_seconds', 0.0)):.3f}",
                },
            )
            st = str(i.get("status", ""))
            msg = str(i.get("message", ""))
            if st in ("failed", "timeout"):
                f = ET.SubElement(tc, "failure", {"message": msg[:500]})
                f.text = msg
            elif st in ("error", "crashed"):
                e = ET.SubElement(tc, "error", {"message": msg[:500]})
                e.text = msg
            elif st == "skipped":
                ET.SubElement(tc, "skipped", {"message": msg[:500]})
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def _write_status(path: Path | None, payload: dict[str, Any]) -> None:
    if path is None:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def _run_batch(
    batch_index: int,
    native_suites: list[Any],
    project_root: Path,
    work_dir: Path,
    godot_binary: str,
    plan_path: Path | None,
    process_timeout: float,
    worker_slot: int,
    run_id: str,
    deadline: float,
    abort_event: threading.Event,
    registry: set[subprocess.Popen[str]],
    reg_lock: threading.Lock,
) -> dict[str, Any]:
    suite_rels = [s.path.removeprefix("res://") for s in native_suites]
    if abort_event.is_set() or time.monotonic() >= deadline:
        return {
            "suites": suite_rels,
            "tests": [],
            "status": "unstarted",
            "cov_shard": None,
            "timed_out": False,
            "elapsed": 0.0,
        }

    manifest_path = work_dir / f"batch-{batch_index:04d}.manifest.json"
    result_path = work_dir / f"batch-{batch_index:04d}.result.json"
    events_path = work_dir / f"batch-{batch_index:04d}.events.ndjson"
    log_path = work_dir / f"batch-{batch_index:04d}.log"
    cov_shard: Path | None = None
    cov_cfg: dict[str, Any] = {"enabled": False, "plan_path": None, "output_path": None}
    if plan_path is not None:
        cov_shard = work_dir / f"batch-{batch_index:04d}.coverage.json"
        cov_cfg = {
            "enabled": True,
            "plan_path": str(plan_path),
            "output_path": str(cov_shard),
        }

    manifest = {
        "protocol_version": 4,
        "project_root": str(project_root),
        "runtime": "native",
        "suites": [s.model_dump(mode="json") for s in native_suites],
        "coverage": cov_cfg,
    }
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

    env = os.environ.copy()
    env.update({
        "GD_TOOLS_NATIVE_MANIFEST": str(manifest_path),
        "GD_TOOLS_NATIVE_RESULT": str(result_path),
        "GD_TOOLS_NATIVE_EVENTS": str(events_path),
        "GD_TOOLS_NATIVE_LOG": str(log_path),
        "GD_TOOLS_NATIVE_SCREENSHOT": str(work_dir / f"batch-{batch_index:04d}"),
        "GD_TOOLS_NATIVE_RUN_ID": run_id,
        "GD_TOOLS_SUITE_NAME": native_suites[0].name if len(native_suites) == 1 else "",
        "GD_TOOLS_WORKER_SLOT": str(worker_slot),
    })

    cmd = [
        godot_binary,
        "--headless",
        "--path",
        str(project_root),
        "--script",
        RUNNER_SCRIPT,
        "--log-file",
        str(log_path),
    ]
    t0 = time.monotonic()
    remaining = max(1.0, min(process_timeout, deadline - t0))
    proc = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=env,
        start_new_session=True,
    )
    with reg_lock:
        registry.add(proc)
    timed_out = False
    stdout = ""
    stderr = ""
    try:
        stdout, stderr = proc.communicate(timeout=remaining)
    except (subprocess.TimeoutExpired, TimeoutError):
        timed_out = True
        _kill_process_tree(proc.pid)
        try:
            proc.communicate(timeout=5)
        except Exception:
            pass
    finally:
        with reg_lock:
            registry.discard(proc)
    elapsed = time.monotonic() - t0

    if timed_out:
        return {
            "suites": suite_rels,
            "tests": [
                {
                    "suite": s.name,
                    "name": "<batch-timeout>",
                    "status": "timeout",
                    "duration_seconds": elapsed,
                    "message": f"Batch timed out after {elapsed:.1f}s (suites: {', '.join(suite_rels)})",
                }
                for s in native_suites
            ],
            "status": "timeout",
            "cov_shard": None,
            "timed_out": True,
            "elapsed": elapsed,
        }

    if result_path.is_file():
        try:
            parsed = json.loads(result_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            parsed = None
        if isinstance(parsed, dict):
            status = str(parsed.get("status", "error"))
            return {
                "suites": suite_rels,
                "tests": list(parsed.get("tests") or []),
                "status": status,
                "cov_shard": cov_shard if (cov_shard and cov_shard.is_file()) else None,
                "timed_out": False,
                "elapsed": elapsed,
            }

    tail = "\n".join(x for x in (stdout.strip()[-400:], stderr.strip()[-400:]) if x)
    return {
        "suites": suite_rels,
        "tests": [
            {
                "suite": suite_rels[0] if suite_rels else "<batch>",
                "name": "<engine>",
                "status": "error",
                "duration_seconds": elapsed,
                "message": f"Godot exited {proc.returncode} without result.json: {tail}",
            }
        ],
        "status": "error",
        "cov_shard": None,
        "timed_out": False,
        "elapsed": elapsed,
    }


def run_patch_coverage_gate(
    project_root: Path,
    base_ref: str,
    coverage_dir: Path,
    threshold: float,
    deferred: set[str],
) -> int:
    from gd_tools.changes import collect_changed_lines  # type: ignore
    from gd_tools.coverage import patch as cov_patch  # type: ignore
    from gd_tools.coverage import plan_generator, reporter  # type: ignore

    plan_path = coverage_dir / "plan.json"
    cov_path = coverage_dir / "coverage.json"
    if not plan_path.is_file() or not cov_path.is_file():
        print("Patch coverage: no plan/coverage artifacts — skipping.")
        return 0
    plan = plan_generator.read_plan_json(str(plan_path))
    if not plan.files:
        print("Patch coverage: 0 changed executable production files in scope — PASS.")
        return 0
    data = reporter.read_coverage_json(cov_path)
    changed = collect_changed_lines(project_root, base_ref)
    filtered_changed = {
        p: ranges
        for p, ranges in changed.items()
        if p.as_posix() not in deferred
    }
    if deferred:
        deferred_changed = sorted(p.as_posix() for p in changed if p.as_posix() in deferred)
        if deferred_changed:
            print(f"Deferred to Tier-2 coverage ({len(deferred_changed)} file(s)): {', '.join(deferred_changed)}")
    result = cov_patch.compute_patch_coverage(plan, data, filtered_changed)
    verdict = cov_patch.patch_verdict(result, threshold)
    print(f"Patch coverage: {result.covered}/{result.total} ({result.rate * 100:.1f}%) vs {threshold:.0f}% -> {verdict.upper()}")
    for fm in result.files:
        marker = "OK" if fm.rate * 100 >= threshold else "LOW"
        print(f"  [{marker}] {fm.path}: {fm.covered}/{fm.changed} ({fm.rate * 100:.0f}%) uncovered={fm.uncovered_lines[:15]}")
    if verdict == "fail":
        for fm in result.files:
            if fm.uncovered_lines:
                lines_str = ",".join(str(x) for x in fm.uncovered_lines[:10])
                print(f"::error file={fm.path},line={fm.uncovered_lines[0]}::Uncovered changed lines: {lines_str}")
        return 1
    return 0


def run_suites(args: argparse.Namespace) -> int:
    sys.path.insert(0, str(ROOT / "tools" / "ci"))
    import dep_graph  # noqa: E402
    from gd_tools.native_test.discovery import discover_native_suites  # type: ignore

    project_root = Path(args.project_root).resolve()
    suites = list(args.suites or [])
    if not suites:
        print("No suites supplied.", file=sys.stderr)
        return 2

    godot_binary = args.godot or shutil.which("godot") or "godot"
    cov_out_dir = Path(args.coverage_out_dir)
    if not cov_out_dir.is_absolute():
        cov_out_dir = project_root / cov_out_dir
    deferred = load_deferred_files(Path(args.deferred_files) if args.deferred_files else None)
    plan_path, target_count = prepare_coverage_plan(
        project_root, args.coverage_mode, args.base, cov_out_dir, deferred
    )
    print(
        f"[batched] label={args.label} mode={args.coverage_mode} "
        f"suites={len(suites)} cov_files={target_count}"
    )

    discovered = discover_native_suites(
        project_root,
        suites,
        timeout_seconds=args.test_timeout,
        retries=0,
    )
    by_rel = {s.path.removeprefix("res://"): s for s in discovered}
    missing = [s for s in suites if s.removeprefix("res://") not in by_rel]
    if missing:
        print(f"Warning: {len(missing)} suite(s) skipped by discovery: {missing[:5]}", file=sys.stderr)

    graph = dep_graph.build_graph()
    pure_batches, stateful_batches = partition_suites(
        list(by_rel.keys()), graph["forward"], batch_size=args.batch_size
    )
    print(
        f"[batched] pure_batches={len(pure_batches)} "
        f"({sum(len(b) for b in pure_batches)} suites, batch_size={args.batch_size}) "
        f"stateful_isolated={len(stateful_batches)} "
        f"parallel_pure={args.parallel_pure} parallel_db={args.parallel_db}"
    )

    run_id = uuid.uuid4().hex
    work_dir = Path(tempfile.mkdtemp(prefix="gd-batched-"))
    deadline = time.monotonic() + float(args.watchdog_seconds)
    abort_event = threading.Event()
    registry: set[subprocess.Popen[str]] = set()
    reg_lock = threading.Lock()
    all_tests: list[dict[str, Any]] = []
    cov_shards: list[Path] = []
    completed_suites: list[str] = []
    in_flight_suites: list[str] = []
    unstarted_suites: list[str] = []
    any_fail = False
    any_timeout = False
    t_start = time.monotonic()

    def _run_pool(batches: list[list[str]], workers: int, idx_offset: int) -> None:
        nonlocal any_fail, any_timeout
        if not batches:
            return
        with ThreadPoolExecutor(max_workers=max(1, workers)) as pool:
            futs = {}
            for offset, rel_batch in enumerate(batches):
                bidx = idx_offset + offset
                ns = [by_rel[r] for r in rel_batch]
                fut = pool.submit(
                    _run_batch,
                    bidx,
                    ns,
                    project_root,
                    work_dir,
                    godot_binary,
                    plan_path,
                    float(args.timeout),
                    offset % max(1, workers),
                    run_id,
                    deadline,
                    abort_event,
                    registry,
                    reg_lock,
                )
                futs[fut] = rel_batch
            for fut in as_completed(futs):
                rel_batch = futs[fut]
                res = fut.result()
                all_tests.extend(res["tests"])
                st = res["status"]
                if st == "passed":
                    completed_suites.extend(rel_batch)
                elif st == "unstarted":
                    unstarted_suites.extend(rel_batch)
                    any_timeout = True
                elif st == "timeout":
                    in_flight_suites.extend(rel_batch)
                    any_timeout = True
                    any_fail = True
                    abort_event.set()
                    with reg_lock:
                        for proc in list(registry):
                            _kill_process_tree(proc.pid)
                else:
                    completed_suites.extend(rel_batch)
                    any_fail = True
                if res["cov_shard"] is not None:
                    cov_shards.append(res["cov_shard"])
                print(
                    f"  [{st:7s}] {res['elapsed']:5.1f}s ({len(rel_batch):2d} suite(s)): "
                    f"{', '.join(rel_batch[:3])}{'...' if len(rel_batch) > 3 else ''}",
                    flush=True,
                )

    try:
        _run_pool(pure_batches, args.parallel_pure, 0)
        if not any_timeout:
            _run_pool(stateful_batches, args.parallel_db, len(pure_batches))
        else:
            for b in stateful_batches:
                unstarted_suites.extend(b)

        if plan_path is not None:
            _merge_coverage_json_files(cov_shards, cov_out_dir / "coverage.json")

        if args.junit_xml:
            _write_junit_xml(Path(args.junit_xml), all_tests)
    finally:
        shutil.rmtree(work_dir, ignore_errors=True)

    wall = time.monotonic() - t_start
    passed_cnt = sum(1 for t in all_tests if t.get("status") == "passed")
    failed_cnt = sum(1 for t in all_tests if t.get("status") in ("failed", "timeout", "error", "crashed"))
    print(
        f"[batched] done in {wall:.1f}s: passed={passed_cnt} failed={failed_cnt} "
        f"completed={len(completed_suites)} in_flight={len(in_flight_suites)} unstarted={len(unstarted_suites)}"
    )
    if failed_cnt > 0:
        for t in [x for x in all_tests if x.get("status") in ("failed", "timeout", "error", "crashed")][:20]:
            print(f"::error::{t.get('suite')}/{t.get('name')}: {str(t.get('message', ''))[:300]}", file=sys.stderr)

    exit_code = TIMEOUT_EXIT_CODE if any_timeout else (1 if any_fail else 0)
    _write_status(
        Path(args.status_file) if args.status_file else None,
        {
            "version": 1,
            "label": args.label,
            "timed_out": any_timeout,
            "exit_code": exit_code,
            "watchdog_seconds": args.watchdog_seconds,
            "wall_seconds": round(wall, 2),
            "total_suites": len(by_rel),
            "completed": len(completed_suites),
            "in_flight": len(in_flight_suites),
            "unstarted": len(unstarted_suites),
            "completed_suites": sorted(completed_suites),
            "in_flight_suites": sorted(in_flight_suites),
            "unstarted_suites": sorted(unstarted_suites),
        },
    )

    if exit_code == 0 and args.patch_fail_under is not None and args.coverage_mode == "diff":
        gate_code = run_patch_coverage_gate(
            project_root, args.base, cov_out_dir, float(args.patch_fail_under), deferred
        )
        if gate_code != 0:
            return gate_code

    return exit_code


def self_test() -> int:
    problems: list[str] = []

    if not _is_covered_production_gd("scripts/sim/foo.gd", ["tools"], ["tests"]):
        problems.append("scripts/sim/foo.gd should be covered")
    if _is_covered_production_gd("tests/test_foo.gd", ["tools"], ["tests"]):
        problems.append("tests/test_foo.gd must not be covered")
    if _is_covered_production_gd("tools/ci/bar.gd", ["tools"], ["tests"]):
        problems.append("tools/ci/bar.gd must not be covered")

    fwd = {
        "tests/test_pure_a.gd": {"scripts/sim/a.gd"},
        "tests/test_pure_b.gd": {"scripts/sim/b.gd"},
        "tests/test_db.gd": {"scripts/data/pl_db.gd"},
        "tests/test_ui.gd": {"ui/panel.tscn"},
    }
    pure_b, state_b = partition_suites(list(fwd), fwd, batch_size=2)
    if pure_b != [["tests/test_pure_a.gd", "tests/test_pure_b.gd"]]:
        problems.append(f"pure batching wrong: {pure_b}")
    if state_b != [["tests/test_db.gd"], ["tests/test_ui.gd"]]:
        problems.append(f"stateful isolation wrong: {state_b}")

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        cov_dir = root / "cov"
        write_empty_coverage_pair(cov_dir)
        plan = json.loads((cov_dir / "plan.json").read_text(encoding="utf-8"))
        cov = json.loads((cov_dir / "coverage.json").read_text(encoding="utf-8"))
        if plan["version"] != DEFAULT_PLAN_VERSION or plan["files"] != []:
            problems.append(f"empty plan wrong: {plan}")
        if cov["version"] != DEFAULT_COVERAGE_VERSION or cov["files"] != []:
            problems.append(f"empty coverage wrong: {cov}")

        s1 = root / "s1.json"
        s2 = root / "s2.json"
        s1.write_text(json.dumps({"version": 1, "files": [{"file_id": 0, "hits": {"0": 2, "1": 0}}]}), encoding="utf-8")
        s2.write_text(json.dumps({"version": 1, "files": [{"file_id": 0, "hits": {"0": 3, "1": 1}}]}), encoding="utf-8")
        merged = root / "merged.json"
        _merge_coverage_json_files([s1, s2], merged)
        mdata = json.loads(merged.read_text(encoding="utf-8"))
        if mdata["files"][0]["hits"] != {"0": 5, "1": 1}:
            problems.append(f"coverage merge wrong: {mdata}")

        junit = root / "results.xml"
        _write_junit_xml(junit, [
            {"suite": "test_a", "name": "test_ok", "status": "passed", "duration_seconds": 0.2},
            {"suite": "test_a", "name": "test_bad", "status": "failed", "duration_seconds": 0.3, "message": "boom"},
        ])
        xml_text = junit.read_text(encoding="utf-8")
        if 'failures="1"' not in xml_text or "boom" not in xml_text:
            problems.append(f"junit xml wrong: {xml_text}")

    if problems:
        print("run_batched_tests self-test FAILED:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("run_batched_tests self-test OK (filtering, batching, empty plan, merge, junit).")
    return 0


def main(argv: list[str] | None = None) -> int:
    _maybe_reexec_with_gd_tools_python()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--project-root", default=str(ROOT))
    parser.add_argument("--base", default="origin/main")
    parser.add_argument("--coverage-mode", choices=("diff", "full", "none"), default="diff")
    parser.add_argument("--deferred-files", default="")
    parser.add_argument("--suites", nargs="*", default=[])
    parser.add_argument("--parallel-pure", type=int, default=4)
    parser.add_argument("--parallel-db", type=int, default=2)
    parser.add_argument("--batch-size", type=int, default=16)
    parser.add_argument("--timeout", type=float, default=300.0)
    parser.add_argument("--test-timeout", type=float, default=30.0)
    parser.add_argument("--watchdog-seconds", type=float, default=390.0)
    parser.add_argument("--status-file", default="")
    parser.add_argument("--junit-xml", default="")
    parser.add_argument("--coverage-out-dir", default=".gd-tools/coverage")
    parser.add_argument("--label", default="inline")
    parser.add_argument("--godot", default="")
    parser.add_argument("--patch-fail-under", type=float, default=None)
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    return run_suites(args)


if __name__ == "__main__":
    raise SystemExit(main())
