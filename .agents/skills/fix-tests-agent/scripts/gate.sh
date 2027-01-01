#!/bin/sh
# Exit 0 when an open GitHub issue has label ci-tier2 and is not already
# covered by an open same-repo PR (print numbers).
# Exit 1 when none — agent-orc skips the scheduled tick.
set -eu

issues_json=$(gh issue list --label ci-tier2 --state open --limit 10 --json number)
prs_json=$(gh pr list --state open --limit 50 --json isCrossRepository,headRefName,title,body)

nums=$(
  jq -rn --argjson issues "$issues_json" --argjson prs "$prs_json" '
    def has_ci_tier2_pr:
      any($prs[]?; .isCrossRepository == false and (.headRefName | startswith("fix/ci-tier2-")));
    def ref_nums:
      [ $prs[]
        | select(.isCrossRepository == false)
        | ((.title // "") + "\n" + (.body // ""))
        | scan("(?i)(?:refs|part of|links)\\s+#([0-9]+)")[0]
        | tonumber
      ] | unique;
    if has_ci_tier2_pr then empty
    else
      (ref_nums) as $busy
      | $issues[]
      | select((.number as $n | $busy | index($n)) | not)
      | .number
    end
  '
)

if [ -n "$nums" ]; then
  printf '%s\n' "$nums"
  exit 0
fi

exit 1
