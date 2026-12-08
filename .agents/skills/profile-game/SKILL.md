---
name: profile-game
description: |-
  Find and fix hot CPU paths with the repo profiling kit. Use when anyone
  reports lag, frame hitches, slow Continue, slow season creation, transfer
  market stalls, or phone performance problems. Profile a repeatable scenario,
  name the hotspot, change the smallest thing, and prove the win with a
  before/after summary before claiming a speedup.
---

# Profile game

Performance work starts with a measurement, not a guess. This skill runs the
repo's profilers, reads the shared report, and proves a fix.

Never report a speedup without a `--compare` diff and the function that moved.

## Reach for this first

Trigger words: lag, stutter, hitch, slow Continue, "takes ages" on season
create, transfer window stalls, phone performance, "why is this frame 90 ms".

Stop and profile. Do not change code because a loop "looks slow".

## Tooling

| Platform | Command | Needs |
|----------|---------|-------|
| Desktop, stock Godot | `tools/profile/desktop.sh <scenario>` | Godot 4.7.x only |
| Desktop, native depth | `tools/profile/desktop.sh <scenario> --backend tracy` | `GODOT_TRACY_BIN`, `tracy-capture`, `tracy-csvexport` |
| Android, Perfetto | `tools/profile/android.sh <scenario>` | `adb`, Godot 4.7.2 to export |
| Android, quick names | `tools/profile/android.sh <scenario> --backend remote` | `adb` |
| Android, GDScript zones | `tools/profile/android.sh <scenario> --mode scripting` | as Perfetto |

`--list-scenarios` on either wrapper. Every backend writes `run.json`,
`summary.json`, `summary.md` and (with `--compare`) `diff.json` into `--out`.

## Pick the scenario

| Symptom | Scenario |
|---------|----------|
| Season create is slow | `all-leagues-create` |
| Continue stalls on a busy day | `busy-continue` |
| Market window churns | `market-window` |
| Watched match hitches | `match-watch` |
| First auto clip is slow | `goal-clip` |
| General lag on a phone | `live` |

Scenarios use a throwaway save and cache (`user://profile_<pid>_*`); player
saves are untouched.

## The loop

1. **Baseline.** `tools/profile/desktop.sh <scenario> --out base/`. Keep
   `base/summary.json`. Use the same `--seed` for every run in the comparison.
2. **Attribute.** Read `base/summary.md`: top self time, worst frames and hints.
   The hitch frames list the ranked functions that ran inside them.
3. **Verify cause.** Make the smallest change that moves a named function. If
   the report names SQLite, look at the query; if it names a sim function, look
   at the loop.
4. **Prove it.** Re-run with `--out after/ --compare base/summary.json`. Quote
   the wall, p95 and per-function deltas in the PR or issue comment.

Re-run once before believing a win. Wall time with no matching function change
is noise.

## What good evidence looks like

- `summary.md` before and after, with the same scenario and seed.
- The top self-time row naming the function you changed, and its delta.
- For a hitch fix: worst-frame ms and the frames-over-50 count going down.
- Keep the JSON files; they are the comparison input for the next run.

## Android notes

- Emulator is fine to find the hot function. Final numbers belong on a physical
  phone that is not charging, same device before and after.
- `--mode scripting` adds heavy overhead. Use it to find missed functions, then
  re-measure in `godot` mode.
- The Perfetto template lives in `~/.cache/footballsim-profile`. The wrapper
  patches `export_presets.cfg` temporarily and restores it; never hand-edit the
  committed `Android Debug` preset for a profiling run.
- Keep the `.pftrace`. Drag it into <https://ui.perfetto.dev> when the report is
  not enough.

## Pitfalls

- Headless desktop runs are not frame-capped, so their frame times measure
  throughput, not hitches. Add `--windowed` for hitch questions.
- The first traced frame has no previous sample and is not reported.
- A fresh scratch save is discarded after the run; compare only same-seed runs.
- `godot_scripting` wall time is not real wall time.

## Pointers

- `docs/profiling.md` — short reference.
- Wiki `Profiling` page — setup recipes and `trace_processor` SQL.
- `tools/profile/` — collectors and converters; each has `--self-test`.
- Sim changes must keep determinism and match the wiki Simulation rules; add a
  gd-tools test for the faster path.