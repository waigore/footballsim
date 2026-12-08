# Fixtures constraints

Schedule integrity's named invariants live in `data/fixtures_constraints.json`;
the prose mirror is `data/fixtures_constraints.md`.

`C-FIX-02` covers the schedule: every scheduled fixture in every active
competition, not one competition at a time. Played fixtures are history and
post-season TIE report rows are not calendar fixtures, so neither is in scope.
The `league_fixture` table is keyed by `id` alone, so the schema does not
enforce either fact; the oracle does.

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

Tier A runs `FixtureScheduler.apply` after every league, cup and UEFA install,
then scans the scheduled rows. A double-booking is recorded, never an abort.
Tier C is `tools/formal/fixtures/`; the broken variants duplicate a key and
clash a date.

Do not carry IDs in `.gd` comments; the registry is the machine view.
