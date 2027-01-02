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

# Orc daemon monitor (facade)

Canonical instructions: [`.agents/skills/orc-daemon-monitor/SKILL.md`](../../../.agents/skills/orc-daemon-monitor/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
