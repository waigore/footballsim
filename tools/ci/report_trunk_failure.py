#!/usr/bin/env python3
"""Shared sticky-issue reporter for push-main, Tier 2, and Tier 3 failures.

Reuses the single open issue labelled `ci-tier2` (adding `ci-tier2` + `todo`
and closing duplicate open tickets as `not planned`) or creates it if absent.

Usage:
    python tools/ci/report_trunk_failure.py \
      --tier tier3 \
      --run-url https://github.com/org/repo/actions/runs/123 \
      --sha abcdef12 \
      --failed-jobs 'alloy,census' \
      --artifacts-dir .gd-tools
    python tools/ci/report_trunk_failure.py --dry-run ...
    python tools/ci/report_trunk_failure.py --self-test
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

TIER_LABELS = {
    "push-main": "[Push Main]",
    "tier2": "[Tier 2]",
    "tier3": "[Tier 3 Nightly]",
}
STICKY_LABEL = "ci-tier2"
TODO_LABEL = "todo"
ISSUE_TITLE = "CI tier 2: gate failed on main"


def _read_json(path: Path) -> object | None:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, ValueError):
        return None


def _collect_ux_block(artifacts_dir: Path) -> str:
    data = _read_json(artifacts_dir / "ux_vlm_failures.json")
    if not isinstance(data, list) or not data:
        return ""
    lines = ["", "**UX VLM failures** (live catalogue):", ""]
    for fail in data[:30]:
        if not isinstance(fail, dict):
            continue
        sid = fail.get("screen_id", "?")
        scripts = fail.get("scripts") or []
        joined = ", ".join(str(s) for s in scripts) if scripts else "(no scripts)"
        lines.append(f"- `{sid}` <- `{joined}`")
    return "\n".join(lines)


def _collect_fuzz_block(artifacts_dir: Path) -> str:
    data = _read_json(artifacts_dir / "fuzz-ci.json")
    if not isinstance(data, dict) or data.get("ok", True) is not False:
        return ""
    return (
        "\n**Tier B fuzz** (seed, predicate):\n"
        f"`seed={data.get('seed', '?')} step={data.get('step', '?')} "
        f"predicate={data.get('predicate', '?')}`"
    )


def _collect_alloy_block(artifacts_dir: Path) -> str:
    lines: list[str] = []
    for path in sorted(artifacts_dir.rglob("alloy-*-ci.json")):
        data = _read_json(path)
        if not isinstance(data, dict) or data.get("ok", True) is not False:
            continue
        lines.append(f"- `{path.stem}`: `{data.get('assert', '?')}`")
    legacy = _read_json(artifacts_dir / "alloy-ci.json")
    if isinstance(legacy, dict) and legacy.get("ok", True) is False:
        lines.append(f"- `alloy`: `{legacy.get('assert', '?')}`")
    if not lines:
        return ""
    return "\n**Tier C Alloy** (failing assert):\n" + "\n".join(lines)


def _collect_ui_playtest_block(artifacts_dir: Path) -> str:
    data = _read_json(artifacts_dir / "ui-playtest-failures.json")
    if not isinstance(data, list) or not data:
        return ""
    lines = ["", "**UI playtest robot failures** (`ui-playtest-e2e`):", ""]
    saw_replay = False
    for fail in data[:20]:
        if not isinstance(fail, dict):
            continue
        density = str(fail.get("density", "") or "")
        entry = (
            f"- `{fail.get('viewport', '?')}` (seed `{fail.get('seed', '?')}`) "
            f"`{fail.get('screen_id', '?')}` `{fail.get('rule', '?')}` "
            f"`{fail.get('locator', '?')}`"
        )
        if density:
            entry += f" density `{density}`"
        lines.append(entry)
        replay = fail.get("replay_cmd")
        if isinstance(replay, str) and replay.strip():
            lines.append(f"  - replay: `{replay.strip()}`")
            saw_replay = True
    if not saw_replay:
        lines.append("")
        lines.append("Replay locally: `godot --headless --path . --script res://tools/e2e/ui_playtest.gd`")
    return "\n".join(lines)


def _collect_e2e_gate_block(artifacts_dir: Path) -> str:
    lines: list[str] = []
    for path in sorted(artifacts_dir.rglob("e2e-*-failures.json")):
        data = _read_json(path)
        if not isinstance(data, dict) or data.get("gate") != "e2e_runtime_gate":
            continue
        errors = data.get("errors") or []
        leg = str(data.get("leg") or path.stem)
        script = str(data.get("script") or "?")
        replay = str(data.get("replay") or f"godot --headless --path . --script {script}")
        first = errors[0] if errors and isinstance(errors[0], dict) else {}
        detail = f"{first.get('file', '?')}:{first.get('line', '?')}: {str(first.get('message', '?')).strip()}"
        extra = f" (+{len(errors) - 1} more)" if len(errors) > 1 else ""
        lines.append(f"- `{leg}`: `{detail}`{extra}")
        lines.append(f"  Replay locally: `{replay}`")
    if not lines:
        return ""
    return "\n**E2E runtime gate** (unexpected engine errors):\n\n" + "\n".join(lines)


def build_body(
    tier: str,
    run_url: str,
    sha: str,
    failed_jobs: list[str],
    artifacts_dir: Path,
) -> str:
    tag = TIER_LABELS.get(tier, f"[{tier}]")
    jobs_str = ", ".join(failed_jobs) if failed_jobs else "(see workflow run)"
    blocks = [
        f"Operational CI ticket, not a product report. Labels: `{STICKY_LABEL}` + `{TODO_LABEL}`. Skip elucidation.",
        "",
        "**Owner:** fix-tests-agent. Reproduce the failed jobs, restore the trunk gate, open a fix PR, then close this issue as completed after the fix lands.",
        "",
        f"{tag} trunk gate failed on `main`.",
        "",
        f"**Run:** {run_url}",
    ]
    if sha:
        blocks.append(f"**SHA:** `{sha}`")
    blocks.append(f"**Failed jobs:** {jobs_str}")
    for section in (
        _collect_ux_block(artifacts_dir),
        _collect_fuzz_block(artifacts_dir),
        _collect_alloy_block(artifacts_dir),
        _collect_e2e_gate_block(artifacts_dir),
        _collect_ui_playtest_block(artifacts_dir),
    ):
        if section:
            blocks.append(section)
    return "\n".join(blocks).strip() + "\n"


def parse_failed_jobs(raw: str) -> list[str]:
    text = raw.strip()
    if not text:
        return []
    if text.startswith("{"):
        try:
            obj = json.loads(text)
            if isinstance(obj, dict):
                return sorted(
                    k for k, v in obj.items()
                    if str(v).lower() in ("failure", "timed_out", "cancelled")
                )
        except json.JSONDecodeError:
            pass
    return [item.strip() for item in text.split(",") if item.strip()]


def report_to_github(body: str) -> int:
    subprocess.run(
        [
            "gh", "label", "create", STICKY_LABEL,
            "--description", "Sticky issue for failed CI tier-2/tier-3 gate; fix-tests agent",
            "--color", "B60205",
        ],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    subprocess.run(
        [
            "gh", "label", "create", TODO_LABEL,
            "--color", "0E8A16",
            "--description", "Queued for work",
        ],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    out = subprocess.check_output(
        ["gh", "issue", "list", "--label", STICKY_LABEL, "--state", "open", "--limit", "20", "--json", "number"],
        text=True,
    )
    open_issues = [str(item["number"]) for item in json.loads(out)]
    if open_issues:
        issue = open_issues[0]
        subprocess.run(["gh", "issue", "comment", issue, "--body", body], check=True)
        subprocess.run(
            ["gh", "issue", "edit", issue, "--add-label", STICKY_LABEL, "--add-label", TODO_LABEL],
            check=True,
        )
        for dup in open_issues[1:]:
            subprocess.run(
                [
                    "gh", "issue", "close", dup, "--reason", "not planned",
                    "--comment", f"Duplicate sticky {STICKY_LABEL}; tracking in #{issue}.",
                ],
                check=False,
            )
        print(f"Refreshed sticky issue #{issue}")
    else:
        url = subprocess.check_output(
            [
                "gh", "issue", "create",
                "--title", ISSUE_TITLE,
                "--label", STICKY_LABEL,
                "--label", TODO_LABEL,
                "--body", body,
            ],
            text=True,
        ).strip()
        print(f"Opened sticky issue: {url}")
    return 0


def self_test() -> int:
    problems: list[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        art = Path(tmp)
        (art / "ux_vlm_failures.json").write_text(
            json.dumps([{"screen_id": "league-hub", "scripts": ["scripts/ui/a.gd"]}]),
            encoding="utf-8",
        )
        (art / "fuzz-ci.json").write_text(
            json.dumps({"ok": False, "seed": 42, "step": 7, "predicate": "C-MKT-01"}),
            encoding="utf-8",
        )
        (art / "alloy-market-ci.json").write_text(
            json.dumps({"ok": False, "assert": "noNegativeCash"}),
            encoding="utf-8",
        )
        (art / "ui-playtest-failures.json").write_text(
            json.dumps([{
                "viewport": "desktop",
                "seed": 1400,
                "density": "2x_retina",
                "screen_id": "hub",
                "rule": "overlap",
                "locator": "btn",
                "replay_cmd": "godot --headless --path . --script res://tools/e2e/ui_playtest.gd -- --viewport=desktop --seed=1400",
            }]),
            encoding="utf-8",
        )
        (art / "e2e-toi-august-failures.json").write_text(
            json.dumps(
                {
                    "gate": "e2e_runtime_gate",
                    "leg": "toi-august",
                    "script": "res://tools/e2e/toi_august.gd",
                    "replay": "godot --headless --path . --script res://tools/e2e/toi_august.gd",
                    "error_count": 2,
                    "errors": [
                        {"file": "res://scripts/sim/news/x.gd", "line": 88, "message": "Invalid index 9"}
                    ],
                }
            ),
            encoding="utf-8",
        )
        jobs = parse_failed_jobs('{"alloy":"failure","census":"success","ui":"timed_out"}')
        if jobs != ["alloy", "ui"]:
            problems.append(f"parse_failed_jobs wrong: {jobs}")
        body = build_body("tier3", "https://example.invalid/run/1", "deadbeef", jobs, art)
        for token in (
            "[Tier 3 Nightly]",
            "ci-tier2",
            "todo",
            "fix-tests-agent",
            "league-hub",
            "C-MKT-01",
            "noNegativeCash",
            "overlap",
            "2x_retina",
            "--viewport=desktop --seed=1400",
            "E2E runtime gate",
            "toi-august",
            "Invalid index 9",
            "deadbeef",
        ):
            if token not in body:
                problems.append(f"missing {token!r} in body")
    if problems:
        print("report-trunk-failure self-test FAILED:", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("report-trunk-failure self-test OK (all failure payloads and tier tags verified).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--tier", choices=("push-main", "tier2", "tier3"), default="tier2")
    parser.add_argument("--run-url", default="")
    parser.add_argument("--sha", default="")
    parser.add_argument("--failed-jobs", default="")
    parser.add_argument("--artifacts-dir", default=".gd-tools")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    jobs = parse_failed_jobs(args.failed_jobs)
    body = build_body(args.tier, args.run_url, args.sha, jobs, Path(args.artifacts_dir))
    if args.dry_run:
        print(body)
        return 0
    return report_to_github(body)


if __name__ == "__main__":
    raise SystemExit(main())
