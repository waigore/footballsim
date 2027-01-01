#!/bin/sh
# Shared gate: exit 0 only when open non-draft same-repo PRs are strictly
# below MAX_OPEN_PRS (default 8). If extra arguments follow MAX (or --),
# exec them when the cap passes so agents can combine this cap with their
# own gate command.
set -eu

max=8
if [ $# -gt 0 ]; then
  case "$1" in
    ''|*[!0-9]*) ;;
    *)
      max=$1
      shift
      ;;
  esac
fi
if [ $# -gt 0 ] && [ "$1" = "--" ]; then
  shift
fi

prs_json=$(
  gh pr list --state open --limit 50 \
    --json isCrossRepository,isDraft
)

open_count=$(
  printf '%s\n' "$prs_json" | jq -r '
    map(select(.isCrossRepository == false and .isDraft == false)) | length
  '
)

if [ "$open_count" -ge "$max" ]; then
  exit 1
fi

if [ $# -gt 0 ]; then
  exec "$@"
fi

exit 0
