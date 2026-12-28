#!/bin/sh
# Exit 0 when an open GitHub issue has label todo and is not ci-tier2 (print numbers).
# Exit 1 when none — agent-orc skips the continuous tick.
set -eu

json=$(gh issue list --label todo --state open --limit 50 --json number,labels)

nums=$(printf '%s\n' "$json" | jq -r '.[] | select([.labels[].name] | index("ci-tier2") | not) | .number')

if [ -n "$nums" ]; then
  printf '%s\n' "$nums"
  exit 0
fi

exit 1
