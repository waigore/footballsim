# Rollover constraints

The season boundary's named invariants. The machine view is
`data/rollover_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

The rollover runs one declared sequence. The registry's `steps` array is the
only order — no second list in code or prose — and the run writes one row per
step under `save_meta['rollover_trace']`. The trace is the proof that the order
is not three different lists. A silent Fast-only cycle rollover uses the
registry's `fast_steps` array, writes `save_meta['rollover_trace_<cycle>']` and
the same `rollover_trace`, and runs scoped to that cycle.

The rollover does not own the boundary outcome. It cites the fact another
domain owns and must not restate it:

| Cited ids | Owner | What it says |
|-----------|-------|--------------|
| C-AVAIL-05, C-ELIG-09 | availability, market | the boundary outcome and the cup-tie clear |

| ID | Meaning | Tiers |
|----|---------|-------|
| C-ROLL-01 | On a single-continent save `season_index` and `season_label` move together by exactly one; on a multi-cycle save (Europe, South America, Norwegian calendar year, Swedish calendar year, Australian winter-to-autumn cycle, Korean calendar year) the finishing cycle's pair moves by one while every other cycle's pair is unchanged; a silent Fast-only cycle rollover obeys the same cycle-scoped bump, and the clock never moves backward. | A, C |
| C-ROLL-02 | Every declared step runs exactly once, in the declared order, and the trace holds one row per step; a silent Fast-only cycle rollover runs the declared `fast_steps` sequence in order (including `fast_replenish` right after `fast_dev` and `continental_entries` then `cup_pools` after `cup_pools_reset`) without halting the advance, and on a multi-cycle save each step is scoped to the finishing cycle, mutating nothing in any other cycle. | A, C |
| C-ROLL-03 | After every cycle rollover (Full or mixed and silent Fast-only), every non-stub club in a `detail = 'fast'` league of the finishing cycle fields at least 18 senior players and 2 senior goalkeepers; every newly minted replacement carries a unique id, age 18–25 synced to its date of birth, height 160–210 cm, a canonical role, a unique club shirt number 1–99, sub-stats 1–99 with `ovr` equal to `FCRatings.card`, and an active `player_contract`; stub clubs receive no minted replacement. | A, C |
| C-ROLL-04 | The `detail_switch` step applies queued `pending_detail` transitions for the finishing cycle in one transaction, clears those pending values, keeps every Full league before every Fast league, leaves at least one Full league, promotes any Fast lower tier that receives a relegated custom club (and its upper close-up tiers), bootstraps every upgraded league's clubs (`club_finance`, `club_academy`, synced `player_development`, manager seats, registrations, squad lists and lineups), and preserves downgraded leagues' archives, memberships and active contracts. | A, C |

## Checker

```bash
python tools/constraints/check.py --check --print-summary
python tools/constraints/check.py --plants --print-summary
python tools/constraints/check.py --oracle scripts/sim/league/rollover_constraints.gd
python tools/constraints/check.py --alloy tools/formal/rollover/model.als
```

## For agents

- Registry: `data/rollover_constraints.json`; mirror: this page.
- Tier A: `RolloverConstraints.scan("rollover")`, called from
  `ConstraintOracles.after("rollover", …)`; the replenish context comes from
  `RolloverReplenishScopes.context`.
- Tier C: `tools/formal/rollover/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
