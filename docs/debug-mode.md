# Debug mode

Playtest tooling for desktop and mobile debug builds. Off by default; release
builds never turn it on. Design: the wiki Design Record for in-game debug mode.

## Turning it on

| Where | How |
|-------|-----|
| Desktop | `tools/e2e/launch_game_debug.sh` (or game arg `--debug`) |
| Android / iOS | Always on in the `Android Debug` / `iOS Debug` exports (`debug_mode` feature tag) |
| Port | `--debug-port=N` (default `8765`) |

```bash
tools/e2e/launch_game_debug.sh
tools/e2e/launch_game_debug.sh --restart --debug-port=9000
tools/e2e/launch_game_debug.sh -- --home=ARS --away=LIV
```

The wrapper takes the same flags as `launch_game.sh`, adds `--debug`, and prints
the bridge URL.

When on, `main.gd` mounts one `DebugHost` node and a small `DEBUG :8765` badge
sits at the bottom-right. It never takes taps. When off, nothing is created: no
node, no buffers, no signal connections, no open port.

The host also keeps a session breadcrumb trail: the last 500 screens, pages,
button presses, key shortcuts, match lifecycle events and god-actions, each with
a real timestamp. It reads existing UI signals and input targets; it never uses
sim RNG and never changes a match result.

## Code map

| Path | Role |
|------|------|
| `scripts/debug/debug_mode.gd` | `--debug`, feature tag, `--debug-port` |
| `scripts/debug/debug_host.gd` | Owns every debug part; mounted only when on |
| `scripts/debug/debug_badge.gd` | Theme-styled status badge |
| `scripts/debug/debug_breadcrumbs.gd` | 500-entry session ring buffer |
| `scripts/debug/debug_breadcrumb_sources.gd` | State signals, input targets, match events |

Rules: the sim (`scripts/sim/**`) never loads `scripts/debug/**`. Debug chrome is
built in code from `UiTheme`, so it adds no painted canvas and no catalogue
screen.
