#!/usr/bin/env python3
"""Reopen todo issues that agents close directly, and hand them to review.

Workflow is todo -> resolved -> closed: resolve-issue-agent flips todo to
resolved after the fix merges, and review-issue-agent closes. When a non-owner
closes an issue as completed while it still carries ``todo``, this guard
reopens it, swaps ``todo`` for ``resolved`` and comments, so review-issue-agent
verifies it. Not-planned / duplicate closes and owner closes are left alone.

Reads the ``issues: closed`` event from ``GITHUB_EVENT_PATH`` (or ``--event``).
See docs/pull-requests.md.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys

TODO = "todo"
RESOLVED = "resolved"
COMMENT = (
    "Reopened automatically: this issue was closed while still labelled "
    "`todo`. Issues move `todo` -> `resolved` -> closed, and only the review "
    "step closes them. Swapped `todo` for `resolved` so review-issue-agent "
    "can verify the fix and close it.\n\n"
    "## For agents\n"
    "Do not `gh issue close` a `todo` issue. After the fix PR merges run "
    "`gh issue edit N --add-label resolved --remove-label todo` and leave it "
    "open (`.github/workflows/issue-close-guard.yml`)."
)


def is_violation(
    labels: list[str], state_reason: str | None, actor: str, owner: str
) -> bool:
    if TODO not in labels:
        return False
    if (state_reason or "completed") != "completed":
        return False
    if actor.lower() == owner.lower() or actor.endswith("[bot]"):
        return False
    return True


SELF_TESTS: list[tuple[list[str], str | None, str, bool, str]] = [
    (["todo", "bug"], "completed", "k-junior-claw", True, "agent closes todo"),
    (["todo", "ci-tier2"], None, "k-junior-claw", True, "null reason"),
    (["todo", "resolved"], "completed", "k-junior-claw", True, "half flip"),
    (["resolved", "bug"], "completed", "k-junior-claw", False, "reviewed close"),
    (["enhancement"], "completed", "k-junior-claw", False, "unlabelled"),
    (["todo"], "not_planned", "k-junior-claw", False, "not planned"),
    (["todo"], "duplicate", "k-junior-claw", False, "duplicate"),
    (["todo"], "completed", "Waigore", False, "repo owner"),
    (["todo"], "completed", "github-actions[bot]", False, "bot"),
]


def run_self_test() -> int:
    failed = 0
    for labels, reason, actor, expect, name in SELF_TESTS:
        got = is_violation(labels, reason, actor, "waigore")
        if got != expect:
            failed += 1
            print(f"FAIL {name}: expected={expect} got={got}", file=sys.stderr)
    if failed:
        print(f"{failed} self-test case(s) failed.", file=sys.stderr)
        return 1
    print(f"All {len(SELF_TESTS)} self-test cases passed.")
    return 0


def _gh(*args: str) -> None:
    subprocess.run(["gh", *args], check=True)


def remediate(repo: str, number: int) -> None:
    num = str(number)
    _gh("issue", "reopen", num, "--repo", repo)
    _gh(
        "issue", "edit", num, "--repo", repo,
        "--remove-label", TODO, "--add-label", RESOLVED,
    )
    _gh("issue", "comment", num, "--repo", repo, "--body", COMMENT)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--event", default=os.environ.get("GITHUB_EVENT_PATH"))
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        return run_self_test()
    if not args.event:
        print("No event payload (--event or GITHUB_EVENT_PATH).", file=sys.stderr)
        return 2

    with open(args.event, encoding="utf-8") as fh:
        event = json.load(fh)
    issue = event["issue"]
    repo = event["repository"]["full_name"]
    owner = event["repository"]["owner"]["login"]
    actor = event["sender"]["login"]
    labels = [label["name"] for label in issue.get("labels", [])]
    reason = issue.get("state_reason")
    number = int(issue["number"])

    if not is_violation(labels, reason, actor, owner):
        print(f"#{number}: close by {actor} ({reason}, {labels}) is allowed.")
        return 0
    print(f"#{number}: {actor} closed a todo issue; reopening as resolved.")
    if not args.dry_run:
        remediate(repo, number)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
