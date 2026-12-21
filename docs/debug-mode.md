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

## Breadcrumbs

A 500-entry ring buffer of what the player did: `screen`, `page`, `action`,
`key`, `god_action` and `match` entries, each with `seq`, `t_ms`, `wall`,
`screen`, `target` and `detail`. Sources: a per-frame screen poll, shell /
league / wiki state signals, interest toggles, left clicks and taps (HUD door,
player, pre-match door or the Control under the pointer), key presses (key name
only, never mouse movement) and match lifecycle events. It reads no RNG.

## Match trace

`DebugHost` turns `engine.trace_enabled` on for the live engine and rebinds on
every new match. Every guarded sim call site emits one entry (`pass`, `claim`,
`dribble`, `tackle`, `shot`, `save`, `run_start`, `press_switch`, `gk_dive`,
`out_of_play`, `restart_exec` plus every match event). The last 1,000 entries
are kept, with 600 frames of ball, referee and player kinematics at 10 Hz in
packed arrays. `query()` filters by clock, tick, type and player and adds
one-line timeline strings.

Formal checks: `data/match_trace_constraints.md` (zero perturbation, ledger
parity, frame fidelity); full matches via `tools/sim/match_trace.gd`.

## Capture

Press **F1** (desktop) or tap the draggable **DBG** pill (touch). The frame is
grabbed, the scene tree pauses (the match `paused` flag is untouched) and a
banner asks for a drag-select. Then tag Bug / Enhancement, add a required
comment and Submit. Esc, F1, Cancel or Android Back leaves without saving.

Each incident gets a `DBG-XXXXX` key, shown selectable with a Copy door, and is
written to `user://debug/incidents/<key>/`: `incident.json` (rect, breadcrumbs,
affected Controls; on the match also players / ball / referee in the box, HUD
regions and a summary), `full.png`, `crop.png` and `match_trace.json` (30 s of
actions, 15 s of frames).

## Code map

| Path | Role |
|------|------|
| `scripts/debug/debug_mode.gd` | `--debug`, feature tag, `--debug-port` |
| `scripts/debug/debug_host.gd` | Owns every debug part; mounted only when on |
| `scripts/debug/debug_badge.gd` | Theme-styled status badge |
| `scripts/debug/debug_breadcrumbs.gd` · `debug_breadcrumb_feed.gd` | Ring buffer · signal and input wiring |
| `scripts/debug/debug_screens.gd` · `debug_ui_tree.gd` | Current screen name · pointer target lookup |
| `scripts/sim/match_engine/match_trace.gd` | Pure payload builders (sim side) |
| `scripts/debug/debug_match_trace.gd` · `debug_trace_format.gd` | Trace ring buffers · timeline lines |
| `scripts/debug/debug_capture_flow.gd` · `debug_capture.gd` | Freeze + incident build · select / annotate / key overlay |
| `scripts/debug/debug_incident_store.gd` · `debug_match_probe.gd` | Keys + files · pitch / HUD hit tests, trace window |

Rules: the sim (`scripts/sim/**`) never loads `scripts/debug/**`. Debug chrome is
built in code from `UiTheme`, so it adds no painted canvas and no catalogue
screen.
