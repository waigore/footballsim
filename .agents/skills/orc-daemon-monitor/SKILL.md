---
name: orc-daemon-monitor
description: |-
  Start (or adopt) the local agent-orc daemon for Footballsim outside the agent
  session via systemd on Linux or launchd on macOS, then run a report-only
  monitor that tells the user what every orc agent is doing every 15 minutes.
  Use when the user asks to start/launch/restart orc, start the orc daemon,
  monitor or watch the orc agents, or get periodic orc status.

  Examples:
    - "start orc and monitor it" → start.sh, then 15-min tick loop
    - "orc is already running, just watch it" → start.sh adopts, then loop
    - "how are the agents doing?" with a loop live → run one tick now
---

# Orc daemon monitor

Two scripts, both honouring `ORC_REPO_ROOT` and `ORC_HOME`. If unset, they use `~/footballsim/h` and `~/agent-orc` when those exist; otherwise the repo that contains this skill, and `~/Documents/GitHub/agent-orc` when that install exists.

| Script | Does |
|--------|------|
| `scripts/start.sh` | Adopts a running daemon (rewrites `.orc/agent-orc.pid`) or starts one outside the agent session: systemd user unit on Linux, launchd user agent on macOS. Exit 3 on stacked daemons |
| `scripts/tick.sh [since]` | Read-only report: daemon, per-agent worktree progress, stale worktrees, filtered `orchestrator.log` since the last tick, load, PRs, issue labels |

Paths below are relative to this skill folder. Both scripts run on Linux and macOS (`bash` 3.2+).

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

Kill the loop shell and its `sleep` child; the daemon keeps running. Stop the daemon only on request: `ORC_REPO_ROOT=… "$ORC_HOME/orc-daemon.sh" stop` (`ORC_HOME` defaults as above).
