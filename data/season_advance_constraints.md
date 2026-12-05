# Season advance constraints

The league clock's named invariants. The machine view is
`data/season_advance_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

League time always steps one calendar day at a time. Advance to date reuses the
Continue stack one day at a time with Auto forced, so a watched fixture is
settled by the Auto path rather than held. The run is exclusive: it settles and
ticks every day before the target, lands on the target and leaves that day's
fixtures unplayed.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-ADV-01 | An advance step moves the clock exactly one calendar day. | A, B, C |
| C-ADV-02 | An advance-to-date run lands the clock on the chosen target unless the season completes first. | A, B, C |
| C-ADV-03 | An advance-to-date run never plays a fixture dated on or after its target. | A, B, C |
| C-ADV-04 | After an advance-to-date run, no unplayed fixture is dated before the clock. | A, B |
| C-ADV-05 | The season is complete only when nothing is pending, and a drained run reports complete without a rollover. | A, B |
| C-ADV-06 | No live advance mode remains in the rules row or the save meta. | A |
| C-ADV-07 | An advance-to-date run keeps every unplayed fixture's Watch flag and leaves the interest shortlist untouched. | A, B |

## Checker

```bash
python tools/check_season_advance_constraints.py --check --print-summary
python tools/check_season_advance_constraints.py --plants --print-summary
python tools/check_season_advance_constraints.py --oracle scripts/sim/league/season_advance_constraints.gd
python tools/check_season_advance_constraints.py --alloy tools/formal/season_advance/model.als
```

## For agents

- Registry: `data/season_advance_constraints.json`; mirror: this page.
- Tier A: `SeasonAdvanceConstraints.scan` against the live save and a run context.
- Tier B: `tests/test_season_advance_fuzz.gd` (seeded targets).
- Tier C: `tools/formal/season_advance/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
