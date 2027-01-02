# Rollover constraints

The season boundary's named invariants live in
`data/rollover_constraints.json`; the prose mirror is
`data/rollover_constraints.md`. Both move in the same change.

The registry's `steps` array is the only declared order — no second list in code
or prose. Every rollover appends one row per step to the trace under
`save_meta['rollover_trace']`, and `RolloverConstraints` compares the trace to the
registry. Silent Fast-only cycle rollovers use the registry's `fast_steps` array,
scope every step to the finishing cycle, and also write
`save_meta['rollover_trace_<cycle>']`. The check itself runs through
`ConstraintOracles.after("rollover", …)`.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-ROLL-01 | `season_index` and `season_label` move together by exactly one for the finishing cycle only (including silent Fast-only rollovers), and the clock never moves backward. | A, C |
| C-ROLL-02 | Every declared step runs exactly once, in the declared order; a silent Fast-only rollover runs the declared `fast_steps` sequence (including `fast_replenish` after `fast_dev` and `continental_entries` then `cup_pools` after `cup_pools_reset`) and never halts the advance; on a multi-cycle save steps mutate only the finishing cycle. | A, C |
| C-ROLL-03 | After every cycle rollover, fast-league non-stub clubs field at least 18 seniors and 2 goalkeepers; minted replacements carry unique ids, valid age, birth date, height, role, shirt, sub-stats, card and an active contract; stub clubs take none. | A, C |
| C-ROLL-04 | `detail_switch` applies queued `pending_detail` transitions for the finishing cycle atomically, clears them, keeps Full leagues first, leaves a Full league, promotes a Fast host of a relegated custom club, bootstraps upgraded clubs, and preserves downgraded history. | A, C |

The boundary outcome belongs to availability (`C-AVAIL-05`); cup-ties clearing
belongs to market (`C-ELIG-09`). Both are citations.

## Checker

```bash
python tools/constraints/check.py --domain rollover --check --print-summary
python tools/constraints/check.py --domain rollover --plants --print-summary
python tools/constraints/check.py --domain rollover --oracle scripts/sim/league/rollover_constraints.gd
python tools/constraints/check.py --domain rollover --alloy tools/formal/rollover/model.als
```

Tier A is `ConstraintOracles.after("rollover", …)`. Tier C is
`tools/formal/rollover/`; the broken variants skip, reorder, repeat a step or
drop the last Full league.

Do not carry IDs in `.gd` comments; the registry is the machine view.
