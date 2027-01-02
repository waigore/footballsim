#!/usr/bin/env bash
# Read-only agent-orc status report backed by `orcctl --json`.
# Window = since last tick (or arg "YYYY-MM-DD HH:MM" / "YYYY-MM-DD HH:MM:SS" UTC).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

ORCCTL="$(orc_resolve_orcctl)" || exit 2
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
since_iso="$(orc_utc_iso "$since" 2>/dev/null || true)"
mkdir -p "$ORC_DIR/tmp" && echo "$now" >"$STATE"
cd "$ORC_REPO_ROOT" || exit 2

TMPDIR_TICK="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TICK"' EXIT

"$ORCCTL" --repo-root "$ORC_REPO_ROOT" --timeout 5 --json daemon status >"$TMPDIR_TICK/daemon.json" 2>/dev/null
daemon_rc=$?
if [[ $daemon_rc -eq 0 ]]; then
  "$ORCCTL" --repo-root "$ORC_REPO_ROOT" --timeout 5 --json status >"$TMPDIR_TICK/status.json" 2>/dev/null || true
  "$ORCCTL" --repo-root "$ORC_REPO_ROOT" --timeout 5 --json slots >"$TMPDIR_TICK/slots.json" 2>/dev/null || true
fi
"$ORCCTL" --repo-root "$ORC_REPO_ROOT" --timeout 5 --json worktrees >"$TMPDIR_TICK/worktrees.json" 2>/dev/null || true
"$ORCCTL" --repo-root "$ORC_REPO_ROOT" --timeout 5 --json runs --limit 100 >"$TMPDIR_TICK/runs.json" 2>/dev/null || true
"$ORCCTL" --repo-root "$ORC_REPO_ROOT" --timeout 5 --json stats --since 24h >"$TMPDIR_TICK/stats.json" 2>/dev/null || true

: >"$TMPDIR_TICK/gd_cwds.txt"
while IFS= read -r gpid; do
  [[ -n "$gpid" ]] || continue
  gcwd="$(orc_cwd "$gpid")"
  [[ -n "$gcwd" ]] && printf '%s\n' "$gcwd" >>"$TMPDIR_TICK/gd_cwds.txt"
done < <(pgrep -f 'gd-tools|godot' || true)

echo "=== ORC TICK $now UTC (since $since)"

python3 - "$TMPDIR_TICK" "$daemon_rc" "$ORC_DIR" "$LOG" "$since" "$since_iso" <<'PY'
import json
import os
import subprocess
import sys
import time
from datetime import datetime, timezone

tmp_dir, daemon_rc_s, orc_dir, log_path, since_raw, since_iso = sys.argv[1:]
daemon_rc = int(daemon_rc_s)


def load_json(name):
    path = os.path.join(tmp_dir, name)
    try:
        with open(path, encoding="utf-8") as fh:
            text = fh.read().strip()
        if not text:
            return None
        return json.loads(text)
    except (OSError, json.JSONDecodeError, ValueError):
        return None


def parse_iso(val):
    if not val or not isinstance(val, str):
        return None
    text = val.strip()
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def fmt_dur(seconds):
    if seconds is None:
        return "n/a"
    try:
        secs = int(max(0, round(float(seconds))))
    except (TypeError, ValueError):
        return "n/a"
    if secs < 60:
        return f"{secs}s"
    if secs < 3600:
        return f"{secs // 60}m"
    h, rem = divmod(secs, 3600)
    return f"{h}h{rem // 60:02d}m"


def fmt_idle(seconds):
    if seconds is None:
        return "n/a"
    try:
        secs = float(seconds)
    except (TypeError, ValueError):
        return "n/a"
    if secs < 60:
        return f"{int(round(max(0.0, secs)))}s"
    return f"{int(round(max(0.0, secs) / 60.0))}m"


def tail_last_line(path):
    try:
        with open(path, "rb") as fh:
            fh.seek(0, os.SEEK_END)
            size = fh.tell()
            fh.seek(max(0, size - 4096))
            chunk = fh.read().decode("utf-8", errors="replace")
        lines = [ln for ln in chunk.splitlines() if ln.strip()]
        return lines[-1][:120] if lines else ""
    except OSError:
        return ""


def newest_artifact_age(workdir):
    if not workdir:
        return "none"
    art_dir = os.path.join(workdir, ".gd-tools", "artifacts")
    if not os.path.isdir(art_dir):
        return "none"
    newest = None
    for root, _dirs, files in os.walk(art_dir):
        for fname in files:
            fpath = os.path.join(root, fname)
            try:
                mtime = os.path.getmtime(fpath)
            except OSError:
                continue
            if newest is None or mtime > newest:
                newest = mtime
    if newest is None:
        return "none"
    return f"{max(0, int((time.time() - newest) // 60))}m"


def lookup_pr(branch, cache):
    if not branch or branch in ("main", "HEAD", "-"):
        return "none"
    if branch in cache:
        return cache[branch]
    try:
        proc = subprocess.run(
            [
                "gh", "pr", "list",
                "--head", branch,
                "--state", "all",
                "--json", "number,state",
                "--jq", 'if length > 0 then .[0] | "#\\(.number) \\(.state)" else empty end',
            ],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
        out = proc.stdout.strip() if proc.returncode == 0 else ""
        val = out.splitlines()[0] if out else "none"
    except (OSError, subprocess.SubprocessError):
        val = "none"
    cache[branch] = val
    return val


def read_pidfile(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read().strip()
    except OSError:
        return ""


daemon_data = load_json("daemon.json") or {}
status_data = load_json("status.json")
slots_data = load_json("slots.json")
worktrees_data = load_json("worktrees.json") or {}
runs_data = load_json("runs.json") or {}
stats_data = load_json("stats.json") or {}

gd_cwds = []
try:
    with open(os.path.join(tmp_dir, "gd_cwds.txt"), encoding="utf-8") as fh:
        for line in fh:
            ln = line.strip()
            if ln:
                gd_cwds.append(os.path.realpath(ln))
except OSError:
    pass

now_utc = datetime.now(timezone.utc)

print("--- daemon")
if daemon_rc == 0 and isinstance(status_data, dict) and status_data.get("ok"):
    pid = status_data.get("pid")
    version = status_data.get("version") or "unknown"
    uptime = fmt_dur(status_data.get("uptime_seconds"))
    host = status_data.get("host") or "?"
    port = status_data.get("port")
    endpoint = f"{host}:{port}" if port is not None else host
    paused = bool(status_data.get("daemon_paused"))
    print(f"status=running pid={pid} version={version} uptime={uptime} host={endpoint} paused={'yes' if paused else 'no'}")

    slots_total = status_data.get("slots_total", 0)
    by_state = status_data.get("slots_by_state") or {}
    state_str = ", ".join(f"{k}={v}" for k, v in sorted(by_state.items())) or "none"
    print(f"slots: total={slots_total} ({state_str})")
    print(f"housekeeping: {status_data.get('last_housekeeping') or 'never'}")

    if paused:
        print("FLAG daemon paused")

    if isinstance(slots_data, dict):
        special = []
        for s in slots_data.get("slots") or []:
            flags = []
            if s.get("paused"):
                flags.append("paused")
            if s.get("draining"):
                flags.append("draining")
            if flags:
                special.append(f"{s.get('slot_id')}({'/'.join(flags)})")
        if special:
            print(f"paused/draining slots: {', '.join(special)}")

    pf_raw = read_pidfile(os.path.join(orc_dir, "agent-orc.pid"))
    pf_ok = False
    if pf_raw.isdigit() and pid is not None:
        pf_ok = int(pf_raw) == int(pid)
    if not pf_ok:
        print(f"FLAG pidfile stale (pidfile={pf_raw or 'missing'}, live={pid}); rerun start.sh to sync")
elif daemon_rc == 0:
    pid = daemon_data.get("pid") or "?"
    print(f"status=running pid={pid} (status endpoint unavailable)")
    print("FLAG daemon status API unreachable")
elif daemon_rc == 3:
    pids = [str(p) for p in (daemon_data.get("pids") or [])]
    pid_str = " ".join(pids) or "unknown"
    print(f"status=stacked pids={pid_str}")
    print(f"FLAG stacked daemons ({pid_str})")
elif daemon_rc == 1:
    pid = daemon_data.get("pid") or "?"
    err = daemon_data.get("error") or "unhealthy"
    print(f"status=unhealthy pid={pid} error={err}")
    last = tail_last_line(log_path)
    print(f"FLAG daemon unhealthy (pid={pid}); last log: {last}")
else:
    print("status=stopped")
    last = tail_last_line(log_path)
    print(f"FLAG daemon DOWN; last log: {last}")

worktrees = worktrees_data.get("worktrees") or []
wt_by_path = {}
wt_by_branch = {}
for wt in worktrees:
    p = wt.get("path")
    if p:
        wt_by_path[os.path.realpath(p)] = wt
    b = wt.get("branch")
    if b:
        wt_by_branch[b] = wt

print("--- active runs")
active_runs = (status_data or {}).get("active_runs") or [] if daemon_rc == 0 else []
if not active_runs:
    print("none")
else:
    pr_cache = {}
    for run in active_runs:
        agent = run.get("agent") or "unknown"
        parallel_id = run.get("parallel_id")
        run_id = run.get("run_id") or "?"
        provider = run.get("provider") or "?"
        issue = run.get("issue")
        issue_s = str(issue) if issue not in (None, "") else "none"
        pid = run.get("pid")
        started_dt = parse_iso(run.get("started_at"))
        elapsed = fmt_dur((now_utc - started_dt).total_seconds()) if started_dt else "n/a"
        turns = run.get("turn_count") or 0
        tools = run.get("tool_calls") or 0
        errs = run.get("error_count") or 0
        idle = fmt_idle(run.get("idle_seconds"))
        iters = run.get("iterations") or 1
        resumed = "yes" if run.get("resumed") else "no"
        print(
            f"{agent}[#{parallel_id}] run={run_id} provider={provider} issue={issue_s} "
            f"pid={pid} elapsed={elapsed} turns={turns} tools={tools} errs={errs} "
            f"idle={idle} iter={iters} resumed={resumed}"
        )

        workdir = run.get("workdir") or ""
        wt = None
        if workdir:
            wt = wt_by_path.get(os.path.realpath(workdir))
        if wt is None and run.get("branch"):
            wt = wt_by_branch.get(run.get("branch"))

        branch = (wt or {}).get("branch") or run.get("branch") or "none"
        ahead = (wt or {}).get("commits_ahead")
        dirty = (wt or {}).get("dirty_files")
        untracked = (wt or {}).get("untracked_files")
        ahead_s = ahead if ahead is not None else "?"
        dirty_s = dirty if dirty is not None else "?"
        untracked_s = untracked if untracked is not None else "?"

        target_dir = workdir or ((wt or {}).get("path") or "")
        art_age = newest_artifact_age(target_dir)
        gd_procs = 0
        if target_dir:
            real_wt = os.path.realpath(target_dir)
            prefix = real_wt + os.sep
            for gcwd in gd_cwds:
                if gcwd == real_wt or gcwd.startswith(prefix):
                    gd_procs += 1
        pr = lookup_pr(branch, pr_cache)
        print(
            f"  branch={branch} ahead={ahead_s} dirty={dirty_s} untracked={untracked_s} "
            f"newest_artifact={art_age} gd_procs={gd_procs} pr={pr}"
        )
        activity = run.get("current_activity")
        if activity:
            single = " ".join(str(activity).split())[:140]
            print(f"  activity: {single}")

print("--- inactive worktrees")
inactive = [wt for wt in worktrees if not wt.get("active")]
if not inactive:
    print("none")
else:
    for wt in inactive:
        name = wt.get("name") or "?"
        branch = wt.get("branch") or "none"
        issue = wt.get("issue")
        issue_s = str(issue) if issue not in (None, "") else "none"
        dirty = wt.get("dirty_files")
        untracked = wt.get("untracked_files")
        ahead = wt.get("commits_ahead")
        unfinished = "yes" if wt.get("has_unfinished_work") else "no"
        age_secs = wt.get("age_seconds")
        age_s = fmt_dur(age_secs) if age_secs is not None else "n/a"
        print(
            f"inactive worktree: {name} branch={branch} issue={issue_s} "
            f"dirty={dirty if dirty is not None else '?'} "
            f"untracked={untracked if untracked is not None else '?'} "
            f"ahead={ahead if ahead is not None else '?'} "
            f"unfinished={unfinished} age={age_s}"
        )

print(f"--- runs finished since {since_raw}")
since_dt = parse_iso(since_iso) or parse_iso(since_raw)
finished = []
for row in runs_data.get("runs") or []:
    if row.get("status") == "running":
        continue
    fin_dt = parse_iso(row.get("finished_at"))
    if since_dt is not None and fin_dt is not None and fin_dt >= since_dt:
        finished.append((fin_dt, row))
finished.sort(key=lambda pair: pair[0], reverse=True)
if not finished:
    print("none")
else:
    for _dt, row in finished:
        agent = row.get("agent") or "unknown"
        parallel_id = row.get("parallel_id")
        run_id = row.get("run_id") or "?"
        status = row.get("status") or "?"
        exit_code = row.get("exit_code")
        issue = row.get("issue")
        issue_s = str(issue) if issue not in (None, "") else "none"
        dur = fmt_dur(row.get("duration_seconds"))
        turns = row.get("turn_count") or 0
        errs = row.get("error_count") or 0
        iters = row.get("iterations") or 1
        preserved = "yes" if row.get("worktree_preserved") else "no"
        print(
            f"{agent}[#{parallel_id}] run={run_id} status={status} exit={exit_code} "
            f"issue={issue_s} dur={dur} turns={turns} errs={errs} iter={iters} preserved={preserved}"
        )

print("--- stats (24h)")
stats = stats_data.get("stats") or {}
runs_total = stats.get("runs_total", 0)
runs_ok = stats.get("runs_succeeded", 0)
runs_fail = stats.get("runs_failed", 0)
runs_cancel = stats.get("runs_cancelled", 0)
avg_dur = fmt_dur(stats.get("average_duration_seconds"))
tokens = stats.get("total_tokens", 0)
cost = float(stats.get("cost_usd") or 0.0)
print(
    f"runs={runs_total} (ok={runs_ok} fail={runs_fail} cancel={runs_cancel}) "
    f"avg_dur={avg_dur} tokens={tokens} cost_usd={cost:.4f}"
)
PY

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
