# Orc daemon host setup

Machine setup for the local [agent-orc](../.orc/config.yaml) daemon that lives **outside this repo**. Redo it on every new host. Starting and watching the daemon: skill [`orc-daemon-monitor`](../.agents/skills/orc-daemon-monitor/SKILL.md). `start.sh` delegates to `orcctl daemon start --adopt`, using a systemd user unit on Linux and a launchd user agent on macOS.

## `agy` login under systemd

Needed when any agent in `.orc/config.local.yaml` uses the `agy` (Antigravity) provider.

| | |
|---|---|
| **Symptom** | The agent exits 1 about 60 s into every run and retries forever. Its log in `.orc/logs/<agent>/` says `Authentication required`, then `authentication timed out` |
| **Misleading sign** | `agy` works in your own SSH shell, so the login itself is fine |
| **Cause** | On a host with no keyring service, `agy` finds its saved file login only when `SSH_CONNECTION` or `SSH_TTY` is set. `start.sh` runs the daemon as a systemd user unit, which has neither |
| **Fix** | Set `SSH_CONNECTION` for that unit with the drop-in below |

The unit is `agent-orc-<slug>`, where `<slug>` is `<repo folder>-<8-char sha256 of resolved path>` (printed by `start.sh` as `unit=...`, or listed via `systemctl --user list-units 'agent-orc-*'`). Create `~/.config/systemd/user/<unit>.service.d/agy-login.conf`:

```ini
[Service]
Environment="SSH_CONNECTION=127.0.0.1 0 127.0.0.1 22"
```

The value is a placeholder; `agy` only needs it to be set. The drop-in applies to this unit alone and survives reboots. Renaming or moving the checkout changes the slug, so rename the folder to match.

### Apply

A running daemon keeps its old environment, so it needs a restart. By default `daemon restart` drains active runs before stopping (`--immediate` forces an immediate stop), and unfinished worktrees are kept when `preserve_unfinished_work` is true:

```bash
export ORC_REPO_ROOT="$PWD"
systemctl --user daemon-reload
.agents/skills/orc-daemon-monitor/scripts/orcctl.sh daemon restart
```

Run these from the repo root.

### Check

```bash
systemctl --user show <unit> -p DropInPaths
tr '\0' '\n' < "/proc/$(cat .orc/agent-orc.pid)/environ" | grep '^SSH_CONNECTION='
```

Both should print a value. The next `agy` run should then pass 60 s and end with `run completed ok` in `.orc/logs/orchestrator.log`.

On macOS, `orcctl daemon start` writes `~/Library/LaunchAgents/agent-orc-<slug>.plist`. The systemd drop-in above does not apply.
