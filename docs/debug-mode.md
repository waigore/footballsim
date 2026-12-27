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

Same flags as `launch_game.sh`, plus `--debug`; prints the bridge URL.

When on, `main.gd` mounts one `DebugHost` and a tap-through `DEBUG :8765` badge
(`DEBUG (bridge off)` if the port is busy). When off, nothing is created.

## Breadcrumbs

A 500-entry ring of `screen`, `page`, `action`, `key`, `god_action` and `match`
entries (`seq`, `t_ms`, `wall`, `screen`, `target`, `detail`) from screen polls,
shell / league / wiki signals, clicks and taps (named HUD door, player or
Control), key names and match lifecycle. It reads no RNG.

## Match trace

`DebugHost` turns `engine.trace_enabled` on for each live engine. Every guarded
sim call site emits one entry (`pass`, `claim`, `dribble`, `tackle`, `shot`,
`save`, `run_start`, `press_switch`, `gk_dive`, `out_of_play`, `restart_exec`
plus every match event). It keeps 1,000 entries and 600 frames (10 Hz) of ball,
referee and player kinematics. Formal checks:
`data/match_trace_constraints.md`; full matches via `tools/sim/match_trace.gd`.

## Capture

**F1** (desktop) or the draggable **DBG** pill (touch) grabs the frame, pauses
the tree (match `paused` untouched) and asks for a drag-select, a Bug /
Enhancement tag and a required comment. Esc, F1, Cancel or Back exits. The
banner sits bottom centre in the reserved bottom band above the safe-area inset
and hides while a selection is dragged.

Each incident gets a copyable `DBG-XXXXX` key and is written to
`user://debug/incidents/<key>/`: `incident.json` (rect, breadcrumbs, affected
Controls, plus pitch entities, HUD regions and summary on the match),
`full.png`, `crop.png`, `match_trace.json` (30 s actions, 15 s frames).

## Bridge

Read-only HTTP GET + JSON on `127.0.0.1:<port>`, polled each frame (also while
frozen). Unknown keys or paths give 404 `{error}`; other methods give 405.

```bash
curl 127.0.0.1:8765/health
curl 127.0.0.1:8765/state                 # screen, nav stacks, paused, viewport
curl 127.0.0.1:8765/ui-tree
curl '127.0.0.1:8765/breadcrumbs?limit=50'
curl 127.0.0.1:8765/incidents             # this and earlier sessions
curl 127.0.0.1:8765/incidents/DBG-7K3Q9
curl -o crop.png '127.0.0.1:8765/incidents/DBG-7K3Q9/screenshot?frame=crop'   # or full
curl 127.0.0.1:8765/incidents/DBG-7K3Q9/match-trace
curl 127.0.0.1:8765/match/state           # 404 no_active_match off the match
curl '127.0.0.1:8765/match/trace?window=15&types=pass,shot&player_id=7&include=roster,actions,timeline,frames&limit=200'
adb forward tcp:8765 tcp:8765             # Android debug build
iproxy 8765 8765                          # iOS debug build (libimobiledevice)
```

## Code map

All under `scripts/debug/` unless noted.

| Path | Role |
|------|------|
| `debug_mode.gd` · `debug_host.gd` · `debug_badge.gd` | Switch and port · owner of every part · badge |
| `debug_breadcrumbs.gd` · `debug_breadcrumb_feed.gd` | Ring buffer · signal and input wiring |
| `debug_screens.gd` · `debug_ui_tree.gd` | Screen name · pointer target, affected and full UI tree |
| `scripts/sim/match_engine/match_trace.gd` | Pure payload builders (sim side) |
| `debug_match_trace.gd` · `debug_trace_format.gd` | Trace ring buffers · timeline lines |
| `debug_capture_flow.gd` · `debug_capture.gd` | Freeze + incident build · capture overlay |
| `debug_incident_store.gd` · `debug_match_probe.gd` | Keys + files · pitch / HUD hit tests |
| `debug_bridge.gd` · `debug_bridge_routes.gd` · `debug_http.gd` | Socket poll · endpoints · HTTP framing |

Rules: the sim (`scripts/sim/**`) never loads `scripts/debug/**`. Debug chrome is
built in code from `UiTheme`, so it adds no painted canvas and no catalogue
screen.
