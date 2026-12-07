#!/usr/bin/env python3
"""Fail if main-targeted pull_request workflows declare more than MAX_CHECKS jobs.

Counts top-level jobs across workflows under .github/workflows/ whose
``on.pull_request`` applies to PRs into ``main`` (default when
``pull_request.branches`` is omitted). Excludes workflows that only target
other bases (e.g. android-debug). Matrix expansions are not counted — each
job id is one check name.

Usage:
    python tools/lint/lint_pr_check_budget.py
    python tools/lint/lint_pr_check_budget.py --self-test
"""

from __future__ import annotations

import argparse
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS = ROOT / ".github" / "workflows"
MAX_CHECKS = 15

JOB_RE = re.compile(r"^  ([A-Za-z0-9_-]+):\s*$", re.M)


def _section_body(text: str, header: str) -> str:
    """Return body under a top-level `header:` key until the next top-level key.

    Keeps the body's indentation (does not strip leading spaces on the first line).
    """
    match = re.search(
        rf"^{re.escape(header)}:[ \t]*\n(.*?)(?=^\S|\Z)",
        text,
        re.M | re.S,
    )
    if not match:
        return ""
    return match.group(1)


def targets_main_pull_request(text: str) -> bool:
    on_body = _section_body(text, "on")
    if not on_body:
        if re.search(r"^on:\s*\[([^\]]*)\]", text, re.M):
            bracket = re.search(r"^on:\s*\[([^\]]*)\]", text, re.M)
            return bracket is not None and "pull_request" in bracket.group(1)
        return bool(re.search(r"^on:\s*pull_request\s*$", text, re.M))
    if not re.search(r"^\s{2}pull_request\s*:", on_body, re.M):
        if re.search(r"^\s{2}-\s*pull_request\s*$", on_body, re.M):
            return True
        return bool(re.search(r"^\s{2}pull_request\s*$", on_body, re.M))
    pr_match = re.search(
        r"^\s{2}pull_request\s*:(.*?)(?=^\s{2}\S|\Z)", on_body, re.M | re.S
    )
    if pr_match is None:
        return True
    pr_body = pr_match.group(1)
    branches = re.search(
        r"^\s{4}branches\s*:(.*?)(?=^\s{4}\S|\Z)", pr_body, re.M | re.S
    )
    if branches is None:
        return True
    names = re.findall(r"^\s*-\s*['\"]?([^'\"\n#]+?)['\"]?\s*$", branches.group(1), re.M)
    if not names:
        bracket = re.search(r"\[\s*([^\]]+)\s*\]", branches.group(1))
        if bracket:
            names = [part.strip().strip("'\"") for part in bracket.group(1).split(",")]
    return any(name in ("main", "master") for name in names)


def job_names(text: str) -> list[str]:
    jobs_body = _section_body(text, "jobs")
    if not jobs_body:
        return []
    return JOB_RE.findall(jobs_body)


def collect_budget(workflows_dir: Path = WORKFLOWS) -> tuple[list[tuple[str, str]], int]:
    pairs: list[tuple[str, str]] = []
    if not workflows_dir.is_dir():
        return pairs, 0
    paths = sorted(workflows_dir.glob("*.yml")) + sorted(workflows_dir.glob("*.yaml"))
    for path in paths:
        text = path.read_text(encoding="utf-8")
        if not targets_main_pull_request(text):
            continue
        for job in job_names(text):
            pairs.append((path.name, job))
    return pairs, len(pairs)


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as scratch:
        wf = Path(scratch) / ".github" / "workflows"
        wf.mkdir(parents=True)
        (wf / "ci.yml").write_text(
            "name: CI\n"
            "on:\n"
            "  pull_request:\n"
            "  push:\n"
            "    branches: [main]\n"
            "jobs:\n"
            "  static-lints:\n"
            "    runs-on: ubuntu-latest\n"
            "  constraints-lint:\n"
            "    runs-on: ubuntu-latest\n",
            encoding="utf-8",
        )
        (wf / "automerge.yml").write_text(
            "name: Automerge\n"
            "on:\n"
            "  pull_request:\n"
            "    types: [opened]\n"
            "jobs:\n"
            "  automerge:\n"
            "    runs-on: ubuntu-latest\n",
            encoding="utf-8",
        )
        (wf / "android-debug.yml").write_text(
            "name: Android\n"
            "on:\n"
            "  pull_request:\n"
            "    branches:\n"
            "      - android-debug\n"
            "jobs:\n"
            "  apk:\n"
            "    runs-on: ubuntu-latest\n",
            encoding="utf-8",
        )
        pairs, total = collect_budget(wf)
        names = sorted(job for _, job in pairs)
        if names != ["automerge", "constraints-lint", "static-lints"]:
            problems.append(f"self-test: unexpected jobs {names}")
        if total != 3:
            problems.append(f"self-test: expected total 3, got {total}")
        if any(job == "apk" for _, job in pairs):
            problems.append("self-test: android-debug job was counted")
        if not targets_main_pull_request("on:\n  pull_request:\njobs:\n  a:\n    runs-on: x\n"):
            problems.append("self-test: bare pull_request should target main")
        if targets_main_pull_request(
            "on:\n  pull_request:\n    branches:\n      - android-debug\njobs:\n  a:\n    runs-on: x\n"
        ):
            problems.append("self-test: android-debug-only should not target main")
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("self-test: PR check budget discovery OK")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--max", type=int, default=MAX_CHECKS)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()

    pairs, total = collect_budget()
    print(f"PR check budget: {total} job(s) (max {args.max})")
    for workflow, job in pairs:
        print(f"  {workflow}: {job}")
    if total > args.max:
        print(
            f"FAIL {total} main-PR workflow jobs exceed the cap of {args.max}. "
            "Consolidate jobs; do not add one check per domain.",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
