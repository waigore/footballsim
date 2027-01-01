#!/bin/sh
# Exit 0 when refactor-code-agent should run: no open same-repo refactor PR
# (branch refactor/* or orc/*refactor-code-agent*, or title refactor...)
# and origin/main has at least one commit in the last 4 hours.
# Exit 1 otherwise — agent-orc skips the scheduled tick.
set -eu

prs=$(gh pr list --state open --limit 50 --json isCrossRepository,headRefName,title)
open_refactor=$(
  printf '%s\n' "$prs" | jq -r '
    map(select(
      .isCrossRepository == false and (
        (.headRefName | startswith("refactor/"))
        or (.headRefName | test("refactor-code-agent"))
        or ((.title // "") | test("(?i)^refactor(?:\\(|:|\\s)"))
      )
    ))
    | length
  '
)

if [ "$open_refactor" -gt 0 ]; then
  exit 1
fi

git fetch -q origin main || true
count=$(git rev-list --count --since='4 hours ago' origin/main 2>/dev/null || echo 1)
if [ "$count" -eq 0 ]; then
  exit 1
fi

exit 0
