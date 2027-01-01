#!/usr/bin/env bash
# Read-only agent-orc status report. Window = since last tick (or arg "YYYY-MM-DD HH:MM" UTC).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

ORC_REPO_ROOT="$(cd "$(orc_default_repo_root)" && pwd)"
ORC_DIR="$ORC_REPO_ROOT/.orc"
LOG="$ORC_DIR/logs/orchestrator.log"
STATE="$ORC_DIR/tmp/monitor-last-tick"
NOISE='gate miss|gate or claim miss|gate resolve|tick miss|pulling main| DEBUG |stdout|usage agent='
now="$(orc_utc_now)"
if [[ -n "${1:-}" ]]; then
  since="$1"
elif [[ -f "$STATE" ]]; then
  since="$(cat "$STATE")"
else
  since="$(orc_utc_minutes_ago 15)"
fi
mkdir -p "$ORC_DIR/tmp" && echo "$now" >"$STATE"
cd "$ORC_REPO_ROOT" || exit 2

echo "=== ORC TICK $now UTC (since $since)"

echo "--- daemon"
pid="$(tr -d '[:space:]' <"$ORC_DIR/agent-orc.pid" 2>/dev/null || true)"
alive=no
if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null && orc_is_agent_orc "$pid"; then
  alive=yes
fi
etime=""
if [[ $alive == yes ]]; then
  etime="$(ps -o etime= -p "$pid" | orc_trim)"
fi
echo "pidfile=$pid alive=$alive etime=$etime"
orc_collect_pids "$ORC_REPO_ROOT"
echo "orc processes: ${#ORC_PIDS[@]} (${ORC_PIDS[*]:-none})"
(( ${#ORC_PIDS[@]} > 1 )) && echo "FLAG stacked daemons"
[[ $alive == no && ${#ORC_PIDS[@]} -ge 1 ]] && echo "FLAG untracked daemon (pidfile stale); rerun start.sh to adopt"
[[ $alive == no && ${#ORC_PIDS[@]} -eq 0 ]] && echo "FLAG daemon DOWN; last log: $(tail -1 "$LOG" 2>/dev/null | cut -c1-120)"

echo "--- agents"
active=()
if [[ $alive == yes ]]; then
  child=""
  while IFS= read -r child; do
    [[ -n "$child" ]] || continue
    cwd="$(orc_cwd "$child")"
    w="${cwd#"$ORC_DIR/worktrees/"}"
    w="${w%%/*}"
    active+=("$w")
    wt="$ORC_DIR/worktrees/$w"
    br="$(git -C "$wt" branch --show-current 2>/dev/null)"
    ahead="$(git -C "$wt" rev-list --count origin/main..HEAD 2>/dev/null)"
    dirty="$(git -C "$wt" status -s 2>/dev/null | wc -l | orc_trim)"
    art="$(orc_newest_artifact_epoch "$wt/.gd-tools/artifacts")"
    art_age="none"
    if [[ -n "$art" ]]; then
      art_age="$(( ($(date +%s) - ${art%.*}) / 60 ))m"
    fi
    pr="$(gh pr list --head "$br" --state all --json number,state --jq 'if length > 0 then .[0] | "#\(.number) \(.state)" else empty end' 2>/dev/null)"
    echo "$w pid=$child etime=$(ps -o etime= -p "$child" | orc_trim) cpu=$(ps -o %cpu= -p "$child" | orc_trim)% branch=$br ahead=$ahead dirty=$dirty newest_artifact=$art_age pr=${pr:-none}"
    gd=0
    gpid=""
    while IFS= read -r gpid; do
      [[ -n "$gpid" ]] || continue
      gcwd="$(orc_cwd "$gpid")"
      if [[ "$gcwd" == "$wt" || "$gcwd" == "$wt"/* ]]; then
        gd=$((gd + 1))
      fi
    done < <(pgrep -f 'gd-tools|godot' || true)
    echo "  gd-tools/godot procs in worktree: $gd"
  done < <(pgrep -P "$pid" || true)
fi
(( ${#active[@]} == 0 )) && echo "none"
for d in "$ORC_DIR"/worktrees/*/; do
  [[ -d "$d" ]] || continue
  n="$(basename "$d")"
  [[ " ${active[*]-} " == *" $n "* ]] && continue
  echo "stale worktree: $n dirty=$(git -C "$d" status -s 2>/dev/null | wc -l | orc_trim) ahead=$(git -C "$d" rev-list --count origin/main..HEAD 2>/dev/null)"
done

echo "--- log since $since"
win="$(awk -v s="$since" '/^[0-9]{4}-[0-9]{2}-[0-9]{2} /{in_w=(substr($0,1,19)>=s)} in_w' "$LOG" 2>/dev/null)"
for k in 'ERROR' 'Traceback' 'run completed ok' 'run exited' 'hit cmd max turns' 'created worktree' 'deleted worktree'; do
  printf '%s=%s ' "$k" "$(grep -c -- "$k" <<<"$win" || true)"
done
echo
grep -Ev -- "$NOISE" <<<"$win" | grep -E 'ERROR|Traceback|completed|exited|max turns|created worktree|due for|shutdown' | cut -c1-200 | tail -30

echo "--- load: $(orc_loadavg)"

echo "--- github"
gh pr list --state open --limit 30 --json number,title,mergeStateStatus,autoMergeRequest \
  --jq '.[] | "open #\(.number) [\(.mergeStateStatus)\(if .autoMergeRequest then ",auto" else "" end)] \(.title[0:80])"'
since_iso="$(orc_utc_iso "$since" 2>/dev/null || true)"
if [[ -n "$since_iso" ]]; then
  gh pr list --state merged --limit 20 --json number,title,mergedAt \
    --jq ".[] | select(.mergedAt >= \"$since_iso\") | \"merged #\(.number) \(.mergedAt) \(.title[0:80])\""
fi
for l in "help wanted" question todo resolved ci-tier2; do
  printf '%s=%s ' "$l" "$(gh issue list --label "$l" --state open --limit 200 --json number --jq length)"
done
echo
gh issue list --label ci-tier2 --state open --json number,title --jq '.[] | "ci-tier2 #\(.number) \(.title[0:80])"'
echo "=== END"
