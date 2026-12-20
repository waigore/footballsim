# Substitutions Alloy model

The Tier C proof for the substitutions constraint registry. The model lives here
and runs on CI tier 2 only.

## Scope

| Predicate | Signature or assert |
|-----------|---------------------|
| C-SUB-01 | `sub01`, `C_SUB_01` |
| C-SUB-02 | `sub02`, `C_SUB_02` |
| C-SUB-03 | `sub03`, `sub03share`, `sub03token`, `C_SUB_03` (window limit, final-window sharing, stoppage-token hygiene) |
| C-SUB-04 | `sub04injury`, `C_SUB_04` (injury: spend only when a body comes on, own stoppage, keeper cover) |
| C-SUB-05 | `sub05`, `C_SUB_05` |
| C-SUB-06 | `sub06`, `C_SUB_06` |
| C-SUB-07 | `sub07`, `C_SUB_07` |
| C-SUB-08 | `sub08pick`, `C_SUB_08` (condition-adjusted order, job group, no re-entry) |
| C-SUB-09 | `sub09cause`, `C_SUB_09` (open-play fatigue, keeper exclusion, foul victim) |
| C-SUB-10 | `sub10entry`, `C_SUB_10` (substitute enters at carried condition) |
| C-SUB-11 | `sub11whoOff`, `C_SUB_11` (highest-need outfielder; need floor) |
| C-SUB-12 | `sub12trigger`, `C_SUB_12` (earliest clock, per-stoppage gap floors and roll caps) |
| C-SUB-13 | `sub13bench`, `C_SUB_13` (fit, eligible named bench; empty short bench; no out entry) |
| C-SUB-14 | `sub14batch`, `C_SUB_14` (batch cap, follow-on need floor, late reserve) |


`Team` carries the named-bench, change and window counters, the extra-time
grant, the keeper-slot flag, the named-bench availability flags and the
entries counter. `Bool` distinguishes extra time from its grant; `Cover` names
which body filled the gloves.
`Entry` and `TiredLegs` hold the carried-condition and ordinary-change floors.

## Broken variants

| Variant | Predicate |
|---------|-----------|
| `broken/bench_over_cap.als` | C-SUB-01 |
| `broken/sixth_change.als` | C-SUB-02 |
| `broken/extra_window.als` | C-SUB-03 |
| `broken/et_grant_too_big.als` | C-SUB-05 |
| `broken/keeperless.als` | C-SUB-06 |
| `broken/cover_spend.als` | C-SUB-07 |
| `broken/injury_short_with_bench.als` | C-SUB-04 |
| `broken/injury_shared_stoppage.als` | C-SUB-04 |
| `broken/keeper_injury_window.als` | C-SUB-04 |
| `broken/selection_reentry.als` | C-SUB-08 |
| `broken/fatigue_closed_play.als` | C-SUB-09 |
| `broken/entry_fresh.als` | C-SUB-10 |
| `broken/tired_off_wrong.als` | C-SUB-11 |
| `broken/tired_too_early.als` | C-SUB-12 |
| `broken/tired_roll_over_cap.als` | C-SUB-12 |
| `broken/follow_roll_over_cap.als` | C-SUB-12 |
| `broken/unavailable_bench_sub.als` | C-SUB-13 |
| `broken/stale_stoppage_token.als` | C-SUB-03 |
| `broken/window_reused_prior.als` | C-SUB-03 |
| `broken/final_window_refused.als` | C-SUB-03 |
| `broken/oversized_batch.als` | C-SUB-14 |
| `broken/follow_on_below_floor.als` | C-SUB-14 |
| `broken/reserve_spent.als` | C-SUB-14 |


## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/substitutions/model.als \
  --broken-from data/substitutions_plants.json
```

Drift gate:
`python tools/constraints/check.py --domain substitutions --check --alloy tools/formal/substitutions/model.als`.
