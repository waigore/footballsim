# Season advance constraints

The league clock's named invariants. The machine view is
`data/season_advance_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

League time always steps one calendar day at a time. Advance to date reuses the
Continue stack one day at a time with Auto forced, so a watched fixture is
settled by the Auto path rather than held. The run is exclusive: it settles and
ticks every day before the target, lands on the target and leaves that day's
fixtures unplayed.

The player may stop the run. A stop is cooperative: it finishes the day that is
already settling (its remaining fixtures, deferred clashes and clock move) and
halts on the next date, so no day is ever half-played. A stop before any day
begins lands on the clock date with no extra fixture played; a stop during a day
lands on the next date. A stopped run therefore ends on a settled day between its
start date and the target inclusive, and never plays a fixture on or after its
landed clock.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-ADV-01 | An advance step moves the clock exactly one calendar day. | A, B, C |
| C-ADV-02 | An uncancelled advance-to-date run lands on the chosen target unless the season completes first; a stopped run lands on a settled day between its start and the target inclusive. | A, B, C |
| C-ADV-03 | An advance-to-date run lands no later than its target and never plays a fixture dated on or after its landed clock. | A, B, C |
| C-ADV-04 | After an advance-to-date run, no unplayed fixture is dated before the clock. | A, B |
| C-ADV-05 | The season is complete only when nothing is pending, and a drained run reports complete without a rollover. | A, B |
| C-ADV-06 | No live advance mode remains in the rules row or the save meta. | A |
| C-ADV-07 | An advance-to-date run keeps every unplayed fixture's Watch flag and leaves the interest shortlist untouched. | A, B |

## Checker

```bash
python tools/constraints/check_season_advance_constraints.py --check --print-summary
python tools/constraints/check_season_advance_constraints.py --plants --print-summary
python tools/constraints/check_season_advance_constraints.py --oracle scripts/sim/league/season_advance_constraints.gd
python tools/constraints/check_season_advance_constraints.py --alloy tools/formal/season_advance/model.als
```

## For agents

- Registry: `data/season_advance_constraints.json`; mirror: this page.
- Tier A: `SeasonAdvanceConstraints.scan` against the live save and a run context.
- Tier B: `tests/test_league_advance_date.gd` (seeded targets).
- Tier C: `tools/formal/season_advance/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
