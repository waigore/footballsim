---
name: orc-daemon-monitor
description: |-
  Start (or adopt) the local agent-orc daemon for Footballsim outside the agent
  session via a systemd user unit, then run a report-only monitor that tells
  the user what every orc agent is doing every 15 minutes. Use when the user
  asks to start/launch/restart orc, start the orc daemon, monitor or watch the
  orc agents, or get periodic orc status.

  Examples:
    - "start orc and monitor it" → start.sh, then 15-min tick loop
    - "orc is already running, just watch it" → start.sh adopts, then loop
    - "how are the agents doing?" with a loop live → run one tick now
---

# Orc daemon monitor

Two scripts, both honouring `ORC_REPO_ROOT` (default `~/footballsim/h`) and `ORC_HOME` (default `~/agent-orc`):

| Script | Does |
|--------|------|
| `scripts/start.sh` | Enables linger; adopts a running daemon (rewrites `.orc/agent-orc.pid`) or starts one as systemd user unit `agent-orc-<repo>`; exit 3 on stacked daemons |
| `scripts/tick.sh [since]` | Read-only report: daemon, per-agent worktree progress, stale worktrees, filtered `orchestrator.log` since the last tick, load, PRs, issue labels |

Paths below are relative to this skill folder.

## 1. Start

Run `scripts/start.sh`. Never launch with `orc-daemon.sh start` or `uv run agent-orc` from an agent shell: the agent host SIGKILLs leftover children when the session ends, which silently kills the daemon.

- **adopted / started** → continue.
- **exit 3 (stacked)** → stop; show the PIDs and ask the user which to keep. Do not kill anything yourself.
- **exit 2** → show the error and the `daemon.out` tail; stop.

Starting fresh never deletes leftover worktrees; tick lists them.

## 2. Arm the loop

Check the terminals folder for a live shell already printing `AGENT_LOOP_TICK_orc_monitor`; reuse it rather than arming a second. Otherwise start a background shell titled `orc monitor tick every 15m`, notifying on `^AGENT_LOOP_TICK_orc_monitor`:

```bash
while true; do sleep 900; echo 'AGENT_LOOP_TICK_orc_monitor {"prompt":"orc-daemon-monitor tick"}'; done
```

Then run one tick immediately. The loop dies with the agent session; the daemon does not.

## 3. Each tick

Run `scripts/tick.sh` and report in plain English, leading with what changed since the last tick:

- Daemon up/down, uptime; any `FLAG` line verbatim.
- Each active agent: worktree role, issue/branch, elapsed, commits ahead, dirty files, newest artifact age, PR (as a link).
- Runs completed / exited / max-turn retries, new ERROR or Traceback lines.
- PRs merged in the window and open PRs that are BLOCKED/DIRTY; `ci-tier2` issues (links).

Interpreting progress:

- Not stalled: artifacts fresh, commits growing, or gd-tools/godot procs present. Runs of 40–110 min (fix-tests longer) are normal.
- Flag (don't act): no artifacts and no commits for ~60 min; commits ahead but no PR; a branch already owned by another open PR; load above ~10.
- Review/fix-tests gate misses are idle, not faults.

## Never

- Restart, stop, or kill the daemon, agents, gd-tools, or worktrees from a tick. If the daemon is down, report it and ask whether to rerun `scripts/start.sh` (save dirty worktree diffs to `.orc/tmp/` first).
- Restate a previous tick's PR state without the fresh `tick.sh` output; say so explicitly when correcting it.

## Stop

Kill the loop shell and its `sleep` child; the daemon keeps running. Stop the daemon only on request: `ORC_REPO_ROOT=… ~/agent-orc/orc-daemon.sh stop`.
