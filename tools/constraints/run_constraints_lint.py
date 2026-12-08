#!/usr/bin/env python3
"""Run every landed domain constraint lint in parallel, then the cross-domain pass.

One PR status check (`constraints-lint`) replaces one GHA job per domain.
Each domain still runs the same CLI flags CI used before (--self-test, --check,
--plants when present, --oracle, --alloy when present, --prove for league-setup).

Usage:
    python tools/constraints/run_constraints_lint.py
    python tools/constraints/run_constraints_lint.py --workers 8
    python tools/constraints/run_constraints_lint.py --self-test
"""

from __future__ import annotations

import argparse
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


def landed_domains(root: Path = ROOT) -> list[str]:
    out: list[str] = []
    for domain, meta in sorted(registry.DOMAINS.items(), key=lambda item: item[1]["slug"]):
        paths = registry.domain_paths(domain, root)
        cli = root / "tools" / "constraints" / f"check_{meta['slug']}_constraints.py"
        if paths["registry"].is_file() and cli.is_file():
            out.append(domain)
    return out


def domain_commands(domain: str, root: Path = ROOT) -> list[list[str]]:
    meta = registry.DOMAINS[domain]
    paths = registry.domain_paths(domain, root)
    cli = root / "tools" / "constraints" / f"check_{meta['slug']}_constraints.py"
    py = str(cli)
    cmds: list[list[str]] = [
        [PYTHON, py, "--self-test"],
        [PYTHON, py, "--check", "--print-summary"],
    ]
    if paths["plants"].is_file():
        cmds.append([PYTHON, py, "--plants", "--print-summary"])
    if paths["oracle"].is_file():
        cmds.append([PYTHON, py, "--oracle", str(paths["oracle"])])
    if paths["model"].is_file():
        cmds.append([PYTHON, py, "--alloy", str(paths["model"])])
    if domain == "league-setup":
        cmds.append([PYTHON, py, "--prove"])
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
    script = root / "tools" / "constraints" / "check_constraints_all.py"
    exit_code = 0
    for args in (["--self-test"], ["--check"], ["--bench"]):
        code, text = _run_cmd([PYTHON, str(script), *args], str(root))
        print(f"$ tools/constraints/check_constraints_all.py {' '.join(args)}")
        if text:
            print(text)
        if code != 0:
            exit_code = code
    return exit_code


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        tools = root / "tools" / "constraints"
        tools.mkdir(parents=True)
        (tools / "check_lineup_constraints.py").write_text("#!/usr/bin/env python3\n", encoding="utf-8")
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
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: domain discovery and command selection OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=0,
                        help="process pool size (0 = cpu count)")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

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
    if failures or cross != 0:
        if failures:
            print("FAIL domains: " + ", ".join(sorted(failures)), file=sys.stderr)
        if cross != 0:
            print("FAIL cross-domain pass", file=sys.stderr)
        return 1
    print(f"All {len(domains)} domains and the cross-domain pass passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
