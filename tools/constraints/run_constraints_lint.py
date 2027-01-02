#!/usr/bin/env python3
"""Run every landed domain constraint lint in parallel, then the cross-domain pass.

One PR status check (`constraints-lint`) replaces one GHA job per domain. Each
domain runs through the one family CLI (`check.py --domain <slug>`) with the same
flags CI used before (--self-test, --check, --plants when present, --oracle,
--alloy when present, --prove for league-setup).

Usage:
    python tools/constraints/run_constraints_lint.py
    python tools/constraints/run_constraints_lint.py --workers 8
    python tools/constraints/run_constraints_lint.py --self-test
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import constraints_registry as registry  # noqa: E402

ROOT = registry.ROOT
PYTHON = sys.executable
CLI = ROOT / "tools" / "constraints" / "check.py"


def landed_domains(root: Path = ROOT) -> list[str]:
    out: list[str] = []
    for domain, meta in sorted(registry.DOMAINS.items(), key=lambda item: item[1]["slug"]):
        paths = registry.domain_paths(domain, root)
        if paths["registry"].is_file():
            out.append(domain)
    return out


def domain_commands(domain: str, root: Path = ROOT) -> list[list[str]]:
    slug = registry.DOMAINS[domain]["slug"]
    paths = registry.domain_paths(domain, root)
    py = str(CLI)
    lead = [PYTHON, py, "--domain", slug]
    cmds: list[list[str]] = [
        [*lead, "--self-test"],
        [*lead, "--check", "--print-summary"],
    ]
    if paths["plants"].is_file():
        cmds.append([*lead, "--plants", "--print-summary"])
    if paths["oracle"].is_file():
        cmds.append([*lead, "--oracle", str(paths["oracle"])])
    if paths["model"].is_file():
        cmds.append([*lead, "--alloy", str(paths["model"])])
    if domain in ("league-setup", "seed-ratings"):
        cmds.append([*lead, "--prove"])
    return cmds


def _run_cmd(cmd: list[str], cwd: str) -> tuple[int, str]:
    proc = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    chunks: list[str] = []
    if proc.stdout:
        chunks.append(proc.stdout.rstrip())
    if proc.stderr:
        chunks.append(proc.stderr.rstrip())
    return proc.returncode, "\n".join(chunks)


def run_domain(domain: str, root_str: str) -> tuple[str, int, float, str]:
    root = Path(root_str)
    started = time.perf_counter()
    logs: list[str] = []
    exit_code = 0
    for cmd in domain_commands(domain, root):
        code, text = _run_cmd(cmd, str(root))
        label = " ".join(cmd[1:])
        if text:
            logs.append(f"$ {label}\n{text}")
        else:
            logs.append(f"$ {label}")
        if code != 0:
            exit_code = code
            break
    elapsed = time.perf_counter() - started
    return domain, exit_code, elapsed, "\n\n".join(logs)


def run_cross_domain(root: Path = ROOT) -> int:
    exit_code = 0
    for args in (["--self-test"], ["--check"], ["--bench"]):
        code, text = _run_cmd([PYTHON, str(CLI), "--all", *args], str(root))
        print(f"$ tools/constraints/check.py --all {' '.join(args)}")
        if text:
            print(text)
        if code != 0:
            exit_code = code
    return exit_code


def _git_show_text(root: Path, ref: str, rel: str) -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", f"{ref}:{rel}"],
            cwd=str(root),
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def _predicate_ids(raw_json: str) -> dict[str, dict]:
    try:
        data = json.loads(raw_json)
    except (json.JSONDecodeError, ValueError):
        return {}
    out: dict[str, dict] = {}
    for item in data.get("predicates") or []:
        if isinstance(item, dict) and item.get("id"):
            out[str(item["id"])] = item
    return out


def check_monotonic_predicates(
    root: Path,
    base_ref: str,
    changed_files: list[str] | None = None,
) -> list[str]:
    if changed_files is None:
        try:
            out = subprocess.check_output(
                ["git", "diff", "--name-only", "--diff-filter=M", f"{base_ref}...HEAD"],
                cwd=str(root),
                text=True,
                stderr=subprocess.DEVNULL,
            )
            changed_files = [ln.strip().replace("\\", "/") for ln in out.splitlines() if ln.strip()]
        except (subprocess.CalledProcessError, FileNotFoundError):
            return []
    problems: list[str] = []
    for rel in sorted(changed_files):
        if not (rel.startswith("data/") and rel.endswith("_constraints.json")):
            continue
        base_raw = _git_show_text(root, base_ref, rel)
        head_path = root / rel
        if base_raw is None or not head_path.is_file():
            continue
        base_preds = _predicate_ids(base_raw)
        head_preds = _predicate_ids(head_path.read_text(encoding="utf-8"))
        for pid, meta in sorted(base_preds.items()):
            if pid in head_preds:
                continue
            if str(meta.get("status", "")).lower() == "deprecated":
                continue
            problems.append(
                f"{rel}: predicate {pid} was removed without status='deprecated' relative to {base_ref}"
            )
    return problems


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        data = root / "data"
        data.mkdir()
        (data / "lineup_constraints.json").write_text('{"version":1,"predicates":[]}\n', encoding="utf-8")
        (data / "constraint_ownership.json").write_text(
            '{"version":1,"domains":["lineup"],"facts":[]}\n', encoding="utf-8")
        found = landed_domains(root)
        if found != ["lineup"]:
            problems.append(f"self-test: landed_domains expected ['lineup'], got {found}")
        cmds = domain_commands("lineup", ROOT)
        joined = [" ".join(cmd) for cmd in cmds]
        if not any("--self-test" in cmd for cmd in joined):
            problems.append("self-test: lineup commands missing --self-test")
        if not any("--check" in cmd for cmd in joined):
            problems.append("self-test: lineup commands missing --check")
        if not any("--plants" in cmd for cmd in joined):
            problems.append("self-test: lineup commands missing --plants")
        if not any("--oracle" in cmd for cmd in joined):
            problems.append("self-test: lineup commands missing --oracle")
        if not any("--alloy" in cmd for cmd in joined):
            problems.append("self-test: lineup commands missing --alloy")
        prove_cmds = [" ".join(cmd) for cmd in domain_commands("league-setup", ROOT)]
        if not any("--prove" in cmd for cmd in prove_cmds):
            problems.append("self-test: league-setup commands missing --prove")
        cond_cmds = [" ".join(cmd) for cmd in domain_commands("conditions", ROOT)]
        if any("--plants" in cmd for cmd in cond_cmds):
            problems.append("self-test: conditions should skip --plants")
        if any("--alloy" in cmd for cmd in cond_cmds):
            problems.append("self-test: conditions should skip --alloy")
        b_ids = _predicate_ids('{"predicates":[{"id":"C-1"},{"id":"C-2","status":"deprecated"}]}')
        if sorted(b_ids) != ["C-1", "C-2"]:
            problems.append(f"self-test: predicate id parsing failed: {b_ids}")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: domain discovery and command selection OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=0,
                        help="process pool size (0 = cpu count)")
    parser.add_argument("--base", default="",
                        help="optional git base ref for diff-local predicate monotonicity")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

    mono_failures = check_monotonic_predicates(ROOT, args.base.strip()) if args.base.strip() else []

    domains = landed_domains()
    if not domains:
        print("FAIL no landed constraint domains found", file=sys.stderr)
        return 1

    workers = args.workers if args.workers > 0 else min(len(domains), os.cpu_count() or 4)
    print(f"constraints-lint: {len(domains)} domains, workers={workers}")
    started = time.perf_counter()
    failures: list[str] = []
    with ProcessPoolExecutor(max_workers=workers) as pool:
        futures = {pool.submit(run_domain, domain, str(ROOT)): domain for domain in domains}
        for future in as_completed(futures):
            domain, code, elapsed, log = future.result()
            status = "OK" if code == 0 else "FAIL"
            print(f"[{status}] {domain} ({elapsed:.2f}s)")
            if log.strip():
                print(log)
            if code != 0:
                failures.append(domain)

    cross = run_cross_domain()
    elapsed = time.perf_counter() - started
    print(f"constraints-lint finished in {elapsed:.2f}s")
    if failures or cross != 0 or mono_failures:
        if failures:
            print("FAIL domains: " + ", ".join(sorted(failures)), file=sys.stderr)
        if mono_failures:
            for line in mono_failures:
                print(f"FAIL monotonic: {line}", file=sys.stderr)
        if cross != 0:
            print("FAIL cross-domain pass", file=sys.stderr)
        return 1
    print(f"All {len(domains)} domains and the cross-domain pass passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
