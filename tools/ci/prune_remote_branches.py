#!/usr/bin/env python3
"""Delete stale remote heads that are safe to drop.

Keeps the default branch, android-debug, ios-debug, and any head with an open
pull request. Deletes a leftover merged head when the tip SHA still matches
the merged pull request. Recreated or never-merged heads wait for an idle
window: two days for tmp/*, seven days otherwise. Activity is the later of
the tip commit date and the latest same-repo pull request update.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import urllib.parse
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Iterable

KEEP_NAMES = frozenset({"android-debug", "ios-debug"})
TMP_PREFIX = "tmp/"
DEFAULT_TMP_IDLE_DAYS = 2
DEFAULT_UNMERGED_IDLE_DAYS = 7

REFS_QUERY = """
query($owner: String!, $name: String!, $after: String) {
  repository(owner: $owner, name: $name) {
    defaultBranchRef { name }
    refs(refPrefix: "refs/heads/", first: 100, after: $after) {
      pageInfo { hasNextPage endCursor }
      nodes {
        name
        target { ... on Commit { oid committedDate } }
      }
    }
  }
}
"""


@dataclass(frozen=True)
class Branch:
    name: str
    sha: str
    committed_at: datetime


@dataclass(frozen=True)
class Pull:
    number: int
    head: str
    sha: str
    state: str
    merged: bool
    updated_at: datetime
    cross_repo: bool


@dataclass(frozen=True)
class Decision:
    name: str
    action: str
    reason: str


def parse_time(value: str) -> datetime:
    text = value.replace("Z", "+00:00")
    parsed = datetime.fromisoformat(text)
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def run_gh(args: list[str]) -> str:
    proc = subprocess.run(
        ["gh", *args],
        check=True,
        capture_output=True,
        text=True,
    )
    return proc.stdout


def fetch_branches(repo: str) -> tuple[str, list[Branch]]:
    owner, name = repo.split("/", 1)
    branches: list[Branch] = []
    default_branch = "main"
    cursor: str | None = None
    while True:
        args = [
            "api",
            "graphql",
            "-f",
            f"query={REFS_QUERY}",
            "-F",
            f"owner={owner}",
            "-F",
            f"name={name}",
        ]
        if cursor:
            args.extend(["-F", f"after={cursor}"])
        payload = json.loads(run_gh(args))
        repository = payload["data"]["repository"]
        default_ref = repository.get("defaultBranchRef") or {}
        default_branch = default_ref.get("name") or default_branch
        refs = repository["refs"]
        for node in refs["nodes"]:
            target = node.get("target") or {}
            oid = target.get("oid")
            committed = target.get("committedDate")
            if not oid or not committed:
                continue
            branches.append(
                Branch(name=node["name"], sha=oid, committed_at=parse_time(committed))
            )
        if not refs["pageInfo"]["hasNextPage"]:
            break
        cursor = refs["pageInfo"]["endCursor"]
    return default_branch, branches


def fetch_pulls(repo: str) -> list[Pull]:
    raw = run_gh(
        [
            "api",
            "--paginate",
            "--slurp",
            f"repos/{repo}/pulls?state=all&per_page=100",
        ]
    )
    pages = json.loads(raw or "[]")
    pulls: list[Pull] = []
    for page in pages:
        for item in page:
            head = item.get("head") or {}
            head_repo = (head.get("repo") or {}).get("full_name")
            pulls.append(
                Pull(
                    number=int(item["number"]),
                    head=head.get("ref") or "",
                    sha=head.get("sha") or "",
                    state=item.get("state") or "",
                    merged=bool(item.get("merged_at")),
                    updated_at=parse_time(item["updated_at"]),
                    cross_repo=head_repo != repo,
                )
            )
    return pulls


def pulls_by_head(pulls: Iterable[Pull]) -> dict[str, list[Pull]]:
    grouped: dict[str, list[Pull]] = {}
    for pull in pulls:
        if pull.cross_repo or not pull.head:
            continue
        grouped.setdefault(pull.head, []).append(pull)
    return grouped


def latest_pull(pulls: list[Pull]) -> Pull | None:
    if not pulls:
        return None
    return max(pulls, key=lambda pull: (pull.updated_at, pull.number))


def activity_at(branch: Branch, pulls: list[Pull]) -> datetime:
    latest = latest_pull(pulls)
    if latest is None:
        return branch.committed_at
    return max(branch.committed_at, latest.updated_at)


def idle_days_for(name: str, tmp_idle_days: int, unmerged_idle_days: int) -> int:
    if name.startswith(TMP_PREFIX):
        return tmp_idle_days
    return unmerged_idle_days


def classify_branch(
    branch: Branch,
    pulls: list[Pull],
    *,
    default_branch: str,
    now: datetime,
    tmp_idle_days: int,
    unmerged_idle_days: int,
) -> Decision:
    if branch.name == default_branch or branch.name in KEEP_NAMES:
        return Decision(branch.name, "keep", "long-lived")
    same_repo = [pull for pull in pulls if not pull.cross_repo]
    if any(pull.state == "open" for pull in same_repo):
        return Decision(branch.name, "keep", "open-pr")

    latest = latest_pull(same_repo)
    if latest is not None and latest.merged and latest.sha == branch.sha:
        return Decision(branch.name, "delete", f"merged-head #{latest.number}")

    idle_days = idle_days_for(branch.name, tmp_idle_days, unmerged_idle_days)
    cutoff = now - timedelta(days=idle_days)
    last_active = activity_at(branch, same_repo)
    if last_active <= cutoff:
        kind = "recreated-merged" if latest is not None and latest.merged else "idle-unmerged"
        return Decision(branch.name, "delete", f"{kind} idle>={idle_days}d")
    return Decision(branch.name, "keep", f"active within {idle_days}d")


def plan(
    branches: list[Branch],
    pulls: list[Pull],
    *,
    default_branch: str,
    now: datetime,
    tmp_idle_days: int,
    unmerged_idle_days: int,
) -> list[Decision]:
    grouped = pulls_by_head(pulls)
    decisions = [
        classify_branch(
            branch,
            grouped.get(branch.name, []),
            default_branch=default_branch,
            now=now,
            tmp_idle_days=tmp_idle_days,
            unmerged_idle_days=unmerged_idle_days,
        )
        for branch in sorted(branches, key=lambda item: item.name)
    ]
    return decisions


def delete_branch(repo: str, name: str) -> None:
    encoded = urllib.parse.quote(name, safe="/")
    run_gh(["api", "-X", "DELETE", f"repos/{repo}/git/refs/heads/{encoded}"])


def render(decisions: list[Decision]) -> None:
    deletes = [item for item in decisions if item.action == "delete"]
    keeps = [item for item in decisions if item.action == "keep"]
    print(f"heads={len(decisions)} delete={len(deletes)} keep={len(keeps)}")
    for item in decisions:
        print(f"{item.action.upper():6} {item.name} ({item.reason})")


def prune(
    repo: str,
    *,
    dry_run: bool,
    tmp_idle_days: int,
    unmerged_idle_days: int,
    now: datetime | None = None,
) -> int:
    default_branch, branches = fetch_branches(repo)
    pulls = fetch_pulls(repo)
    decisions = plan(
        branches,
        pulls,
        default_branch=default_branch,
        now=now or datetime.now(timezone.utc),
        tmp_idle_days=tmp_idle_days,
        unmerged_idle_days=unmerged_idle_days,
    )
    render(decisions)
    if dry_run:
        print("dry-run: no branches deleted")
        return 0

    failures = 0
    for item in decisions:
        if item.action != "delete":
            continue
        try:
            delete_branch(repo, item.name)
            print(f"deleted {item.name}")
        except subprocess.CalledProcessError as exc:
            failures += 1
            err = (exc.stderr or exc.stdout or str(exc)).strip()
            print(f"failed {item.name}: {err}", file=sys.stderr)
    return 1 if failures else 0


def _branch(name: str, sha: str, days_ago: float, now: datetime) -> Branch:
    return Branch(name, sha, now - timedelta(days=days_ago))


def _pull(
    number: int,
    head: str,
    sha: str,
    *,
    state: str,
    merged: bool,
    days_ago: float,
    now: datetime,
    cross_repo: bool = False,
) -> Pull:
    return Pull(
        number=number,
        head=head,
        sha=sha,
        state=state,
        merged=merged,
        updated_at=now - timedelta(days=days_ago),
        cross_repo=cross_repo,
    )


def run_self_test() -> int:
    now = datetime(2026, 12, 27, tzinfo=timezone.utc)
    failures: list[str] = []

    def expect(branch: Branch, pulls: list[Pull], action: str, reason_part: str) -> None:
        decision = classify_branch(
            branch,
            pulls,
            default_branch="main",
            now=now,
            tmp_idle_days=2,
            unmerged_idle_days=7,
        )
        if decision.action != action or reason_part not in decision.reason:
            failures.append(
                f"{branch.name}: got {decision.action}/{decision.reason}, "
                f"want {action}/*{reason_part}*"
            )

    expect(_branch("main", "aaa", 30, now), [], "keep", "long-lived")
    expect(_branch("android-debug", "bbb", 30, now), [], "keep", "long-lived")
    expect(_branch("ios-debug", "ccc", 30, now), [], "keep", "long-lived")
    expect(
        _branch("feat/open", "ddd", 30, now),
        [_pull(1, "feat/open", "ddd", state="open", merged=False, days_ago=30, now=now)],
        "keep",
        "open-pr",
    )
    expect(
        _branch("feat/merged", "eee", 10, now),
        [_pull(2, "feat/merged", "eee", state="closed", merged=True, days_ago=10, now=now)],
        "delete",
        "merged-head #2",
    )
    expect(
        _branch("feat/recreated", "fff2", 3, now),
        [_pull(3, "feat/recreated", "fff1", state="closed", merged=True, days_ago=10, now=now)],
        "keep",
        "active within 7d",
    )
    expect(
        _branch("feat/recreated-old", "ggg2", 8, now),
        [_pull(4, "feat/recreated-old", "ggg1", state="closed", merged=True, days_ago=10, now=now)],
        "delete",
        "recreated-merged",
    )
    expect(_branch("tmp/probe", "hhh", 1, now), [], "keep", "active within 2d")
    expect(_branch("tmp/probe-old", "iii", 2, now), [], "delete", "idle-unmerged idle>=2d")
    expect(_branch("feat/idle", "jjj", 6, now), [], "keep", "active within 7d")
    expect(_branch("feat/stale", "kkk", 7, now), [], "delete", "idle-unmerged idle>=7d")
    expect(
        _branch("feat/commented", "lll", 10, now),
        [_pull(5, "feat/commented", "lll", state="closed", merged=False, days_ago=1, now=now)],
        "keep",
        "active within 7d",
    )
    expect(
        _branch("feat/fork-name", "mmm", 8, now),
        [
            _pull(
                6,
                "feat/fork-name",
                "mmm",
                state="open",
                merged=False,
                days_ago=0,
                now=now,
                cross_repo=True,
            )
        ],
        "delete",
        "idle-unmerged",
    )

    planned = plan(
        [
            _branch("main", "aaa", 0, now),
            _branch("tmp/old", "zzz", 3, now),
        ],
        [],
        default_branch="main",
        now=now,
        tmp_idle_days=2,
        unmerged_idle_days=7,
    )
    if [item.action for item in planned] != ["keep", "delete"]:
        failures.append(f"plan order/actions: {planned}")

    if failures:
        print("SELF-TEST FAIL")
        for item in failures:
            print(f"  {item}")
        return 1
    print("SELF-TEST PASS")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default="")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--tmp-idle-days", type=int, default=DEFAULT_TMP_IDLE_DAYS)
    parser.add_argument(
        "--unmerged-idle-days", type=int, default=DEFAULT_UNMERGED_IDLE_DAYS
    )
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        return run_self_test()
    repo = args.repo or ""
    if not repo:
        print("--repo owner/name is required", file=sys.stderr)
        return 2
    if args.tmp_idle_days < 1 or args.unmerged_idle_days < 1:
        print("idle day windows must be >= 1", file=sys.stderr)
        return 2
    return prune(
        repo,
        dry_run=args.dry_run,
        tmp_idle_days=args.tmp_idle_days,
        unmerged_idle_days=args.unmerged_idle_days,
    )


if __name__ == "__main__":
    raise SystemExit(main())
