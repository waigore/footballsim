# Fixtures constraints

Schedule integrity's named invariants. The machine view is
`data/fixtures_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

`C-FIX-02` is save-wide: every scheduled fixture the save holds, across every
active competition, is in scope. Played fixtures are history and post-season
TIE report rows are not calendar fixtures, so neither is part of the schedule.
The `league_fixture` table is keyed by `id` alone, so nothing in the schema
enforces it; the oracle does.

Cup, UEFA and one-off dates are fixed. A colliding unplayed league fixture is
postponed to the first free midweek in its league window, then to any free
date. A fixed-vs-fixed collision is a calendar authoring error: validate it and
surface it, never move a fixed tie.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FIX-01 | A fixture key is unique on (competition, home, away, matchday). | A, C |
| C-FIX-02 | No club appears in two scheduled fixtures on the same date across all active competitions, with no exception. Played fixtures and post-season TIE report rows are outside the schedule. | A, C |

## Checker

```bash
python tools/constraints/check_fixtures_constraints.py --check --print-summary
python tools/constraints/check_fixtures_constraints.py --plants --print-summary
python tools/constraints/check_fixtures_constraints.py --oracle scripts/sim/league/fixtures_constraints.gd
python tools/constraints/check_fixtures_constraints.py --alloy tools/formal/fixtures/model.als
```

## For agents

- Registry: `data/fixtures_constraints.json`; mirror: this page.
- Tier A: `FixtureScheduler.apply` after every league, cup and UEFA install, then
  `FixturesConstraints.scan("fixtures")` over the scheduled rows.
- Tier B: `tests/test_fixture_scheduler.gd` (seeded, real and generated).
- Tier C: `tools/formal/fixtures/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
