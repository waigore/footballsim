---
name: orc-daemon-monitor
description: |-
  Start (or adopt) the local agent-orc daemon for Footballsim via `orcctl`
  (systemd on Linux or launchd on macOS), then run a report-only monitor that
  uses `orcctl` to tell the user what every orc agent is doing every 15 minutes.
  Use when the user asks to start/launch/restart orc, start the orc daemon,
  monitor or watch the orc agents, or get periodic orc status.

  Examples:
    - "start orc and monitor it" → start.sh, then 15-min tick loop
    - "orc is already running, just watch it" → start.sh adopts, then loop
    - "how are the agents doing?" with a loop live → run one tick now
---

# Orc daemon monitor

Three scripts, all honouring `ORC_REPO_ROOT`, `ORC_HOME`, and `ORC_CTL`. If unset, `ORC_REPO_ROOT` uses `~/footballsim/h` when `.orc` exists there, else the repo containing this skill; `orcctl` is resolved from `ORC_CTL`, `ORC_HOME/.venv/bin/orcctl`, `~/agent-orc/.venv/bin/orcctl`, `~/Documents/GitHub/agent-orc/.venv/bin/orcctl`, then `PATH`.

| Script | Does |
|--------|------|
| `scripts/start.sh` | Wraps `orcctl daemon start --adopt`: adopts a healthy running daemon or starts one outside the agent session (systemd user unit on Linux, launchd user agent on macOS). Exit 3 on stacked daemons |
| `scripts/tick.sh [since]` | Read-only report via `orcctl --json`: daemon & slots, active runs (turns/tools/errors/idle/activity + worktree + PR), inactive worktrees, runs finished since last tick, 24h stats, filtered `orchestrator.log`, load, PRs, issue labels |
| `scripts/orcctl.sh <args...>` | Thin `orcctl` wrapper pre-populated with the resolved `--repo-root` (for read-only drill-downs or user-requested lifecycle commands) |

Paths below are relative to this skill folder. All scripts run on Linux and macOS (`bash` 3.2+).

## 1. Start

Run `scripts/start.sh` (which calls `orcctl daemon start --adopt`). Never launch with `orc-daemon.sh start` or `uv run agent-orc` from an agent shell: the agent host SIGKILLs leftover children when the session ends, which silently kills the daemon.

- **exit 0 (adopted / started)** → continue.
- **exit 3 (stacked)** → stop; show the PIDs and ask the user which to keep. Do not kill anything yourself.
- **exit 1 / 2 (failed / unhealthy / missing `orcctl`)** → show the error and the `daemon.out` tail (if printed); stop.

Starting fresh never deletes leftover worktrees; tick lists them.

## 2. Arm the loop

Check the terminals folder for a live shell already printing `AGENT_LOOP_TICK_orc_monitor`; reuse it rather than arming a second. Otherwise start a background shell titled `orc monitor tick every 15m`, notifying on `^AGENT_LOOP_TICK_orc_monitor`:

```bash
while true; do sleep 900; echo 'AGENT_LOOP_TICK_orc_monitor {"prompt":"orc-daemon-monitor tick"}'; done
```

Then run one tick immediately. The loop dies with the agent session; the daemon does not.

## 3. Each tick

Run `scripts/tick.sh` and report in plain English, leading with what changed since the last tick:

- Daemon status (up/down/unhealthy/stacked), version, uptime, `daemon_paused`, slot state counts, paused/draining slots, housekeeping timestamp; any `FLAG` line verbatim.
- Each active run: agent & slot, `run_id`, provider, issue/branch, elapsed, turns/tools/errors/idle/iterations, resumed flag, commits ahead, dirty/untracked files, newest artifact age, `gd-tools`/`godot` proc count, PR (as a link), and current activity.
- Inactive worktrees (`unfinished=yes/no`, dirty/untracked, commits ahead, age).
- Runs finished in the window (status, exit code, duration, turns/errors/iterations, preserved flag) and 24h stats summary (counts, avg duration, tokens, cost).
- Filtered `orchestrator.log` counts and notable ERROR/Traceback/lifecycle lines.
- PRs merged in the window and open PRs that are BLOCKED/DIRTY; `ci-tier2` issues (links).

Read-only drill-downs when investigating a flagged run:

- `scripts/orcctl.sh trace <run_id> --summary`
- `scripts/orcctl.sh trace <run_id> --errors`
- `scripts/orcctl.sh logs <run_id> --tail 100`
- `scripts/orcctl.sh slots`
- `scripts/orcctl.sh stats --since 24h`

Interpreting progress:

- Not stalled: live `turns`/`tools` advancing (low `idle`), artifacts fresh, commits growing, or `gd-tools`/`godot` procs present. Runs of 40–110 min (fix-tests longer) are normal.
- Flag (don't act): high `idle` with no artifacts and no commits for ~60 min; rising `errs`; commits ahead but no PR; a branch already owned by another open PR; `daemon_paused` or stuck draining slots; load above ~10.
- Review/fix-tests gate misses are idle, not faults.

## Never

- Run mutating `orcctl` commands (`daemon stop`/`restart`, `cancel`, `pause`, `resume`, `scale`, `trigger`, `config set`/`reload`, `worktrees prune`) or kill the daemon, agents, `gd-tools`, or worktrees from a tick. If the daemon is down, report it and ask whether to rerun `scripts/start.sh` (save dirty worktree diffs to `.orc/tmp/` first).
- Restate a previous tick's PR state without the fresh `tick.sh` output; say so explicitly when correcting it.

## Stop

Kill the loop shell and its `sleep` child; the daemon keeps running. Stop or restart the daemon only on explicit user request:

- `scripts/orcctl.sh daemon stop` (drains active runs by default; `--immediate` to force)
- `scripts/orcctl.sh daemon restart`
