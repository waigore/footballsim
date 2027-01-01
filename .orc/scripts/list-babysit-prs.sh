#!/bin/sh
# List eligible same-repo open PRs for babysit-pr-agent in priority order as a
# JSON array of {"number": N} objects for agent-orc issues.command.
# Priority: 0 = conflicted/dirty, 1 = concluded check failure (no active CI),
# 2 = non-draft green mergeable PR missing squash auto-merge (not no-automerge).
# Ties break by oldest createdAt, then PR number.
# With --gate: exit 0 when at least one eligible PR exists, exit 1 otherwise.
set -eu

gate_mode=0
if [ "${1:-}" = "--gate" ]; then
  gate_mode=1
fi

prs_json=$(
  gh pr list --state open --limit 50 \
    --json number,isCrossRepository,isDraft,mergeable,mergeStateStatus,statusCheckRollup,createdAt,autoMergeRequest,labels
)

eligible_json=$(
  printf '%s\n' "$prs_json" | jq -c '
    def active:
      (.status == "IN_PROGRESS" or .status == "QUEUED" or .status == "PENDING"
       or .state == "PENDING" or .state == "IN_PROGRESS");
    def failed:
      (.conclusion == "FAILURE"
       or .conclusion == "TIMED_OUT"
       or .conclusion == "STARTUP_FAILURE"
       or .state == "FAILURE"
       or .state == "ERROR");
    def has_label($name):
      any(.labels[]?; .name == $name);
    def is_conflicted:
      (.mergeable == "CONFLICTING" or .mergeStateStatus == "DIRTY");
    def has_concluded_failure:
      (any(.statusCheckRollup[]?; failed)
       and (any(.statusCheckRollup[]?; active) | not));
    def needs_automerge:
      (.isDraft == false
       and (has_label("no-automerge") | not)
       and .autoMergeRequest == null
       and .mergeable == "MERGEABLE"
       and ((.statusCheckRollup | length) > 0)
       and (any(.statusCheckRollup[]?; active) | not)
       and (any(.statusCheckRollup[]?; failed) | not));
    [ .[]
      | select(.isCrossRepository == false)
      | (if is_conflicted then 0
         elif has_concluded_failure then 1
         elif needs_automerge then 2
         else null end) as $prio
      | select($prio != null)
      | {number: .number, prio: $prio, createdAt: (.createdAt // "")}
    ]
    | sort_by([.prio, .createdAt, .number])
    | map({number})
  '
)

if [ "$gate_mode" -eq 1 ]; then
  count=$(printf '%s\n' "$eligible_json" | jq 'length')
  if [ "$count" -gt 0 ]; then
    exit 0
  fi
  exit 1
fi

printf '%s\n' "$eligible_json"
