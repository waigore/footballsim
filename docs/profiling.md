# Profiling

Find which game functions burn CPU and cause hitches, on desktop and Android.
Stock Godot 4.8 needs no custom build; the deeper tiers are optional.

## Symptom → scenario → command

`<scenario>` is one of `all-leagues-create`, `busy-continue`,
`market-window`, `match-watch`, `goal-clip`, `live` (`--list-scenarios`).

| Symptom | Scenario | Topic |
|---|---|---|
| Season create feels slow | `all-leagues-create` (`--profile-epoch` default `europe`) | build, install, catch-up |
| Continue stalls on a busy day | `busy-continue` | sliced `LeagueBusyJob` |
| Market window churns | `market-window` | AI ticks + deal churn |
| Watched match hitches | `match-watch` | engine + highlights |
| First auto clip is slow | `goal-clip` | 600-tick build chunk |
| General lag on a phone | `live` | interactive boot |

```bash
tools/profile/desktop.sh busy-continue                  # stock Godot, tier 0
tools/profile/desktop.sh busy-continue --backend tracy  # deep native tier
tools/profile/android.sh busy-continue                  # Perfetto, tier 1
tools/profile/android.sh busy-continue --mode scripting # GDScript attribution
```

Android downloads the official Godot 4.8.x Perfetto APK template once into
`~/.cache/footballsim-profile`, exports with a temporary `export_presets.cfg`
(the committed `Android Debug` preset and the CI pipeline stay untouched) and
keeps the `.pftrace` next to the summary. `--backend remote` falls back to the
stock debugger over `adb reverse`. Tracy needs a local `profiler=tracy` Godot
build (`GODOT_TRACY_BIN`) plus `tracy-capture` and `tracy-csvexport`.

Every backend writes `<out>/run.json` and `<out>/summary.{json,md}`. The summary
names GDScript functions by self and inclusive time, hitch frames, scenario
phase walls and diagnostic hints — the same contract on desktop and Android.

## The four-step loop

1. **Baseline.** `tools/profile/desktop.sh <scenario> --out base/`. Keep
   `base/summary.json`.
2. **Attribute.** Read `summary.md`: top self-time functions, the worst frames
   and the hints. `perf_hud` (`--windowed`) shows live fps and worst frame.
3. **Verify cause.** Make the smallest change that moves a named function; do
   not trust a wall-time number that has no hot function behind it.
4. **Prove it.** `tools/profile/desktop.sh <scenario> --out after/ --compare
   base/summary.json` prints the before/after wall, hitch and per-function
   deltas.

## Capture aids (debug builds)

- `--profile-scenario=<name>` enters a repeatable workload using an isolated
  throwaway save/cache (`user://profile_<pid>_*`); player saves are untouched.
- `--perf-hud` overlays live fps, worst frame and memory (windowed builds only).
- The game prints real `DEVICE` and `PERF` lines so `tools/e2e/android_playtest.sh`
  greps and traces line up with phases.

```bash
godot --path . -- --profile-scenario=busy-continue --perf-hud
```

## Pitfalls

- `godot_scripting` tracing (Android) adds heavy overhead — use it for short
  attribution windows only; verify wall time with it off.
- The remote collector auto-continues the engine's first script error; a clean
  boot still profiles.
- `tools/profile/league_busy_time.gd` is the post-fix regression probe
  (`DAY_MIN` matches the current peak busy day).

## Season-create ratchet (tier 2)

`tools/ci/query_ratchet.gd` builds seed **1200**: three leagues, the epochless
full world, and full-world July (`max_july`) and January (`max_january`). It
fails when club/competition query density outgrows
`tools/arch/query_ratchet.json`, or when either catch-up exceeds 500 SQL
queries. Catch-up reports `midseason_catchup` markers. `--trace=<stem>` dumps
statement counts; `--write-candidate` proposes a cheaper store.

## Related / For agents

- Setup recipes (Perfetto template download, Tracy SCons build, `trace_processor`
  queries, emulator vs phone notes): wiki **Profiling** page.
- Collection: `tools/profile/collect_remote.py`, `perfetto.py`, `tracy.py` and
  `summarize.py` (all `--self-test`). `android_export.py` patches and restores
  `export_presets.cfg`.
- Pillars: `REQ-P4-01`..`05` (performance), `REQ-P3-01`/`05` (isolation),
  `REQ-P5-07` (parity).
