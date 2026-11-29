# Fixtures constraints

Schedule integrity's named invariants live in `data/fixtures_constraints.json`;
the prose mirror is `data/fixtures_constraints.md`.

`C-FIX-02` is save-wide: every fixture in every active competition, not one
competition at a time. The `league_fixture` table is keyed by `id` alone, so the
schema does not enforce either fact; the oracle does.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FIX-01 | A fixture key is unique on (competition, home, away, matchday). | A, C |
| C-FIX-02 | No club appears in two fixtures on the same date across all active competitions, with no exception. | A, C |

## Checker

```bash
python tools/check_fixtures_constraints.py --check --print-summary
python tools/check_fixtures_constraints.py --plants --print-summary
python tools/check_fixtures_constraints.py --oracle scripts/sim/league/fixtures_constraints.gd
python tools/check_fixtures_constraints.py --alloy tools/formal/fixtures/model.als
```

Tier A runs after `LeagueFixtures.install` and after a cup round draw. A
double-booking is recorded, never an abort. Tier C is
`tools/formal/fixtures/`; the broken variants duplicate a key and clash a date.

Do not carry IDs in `.gd` comments; the registry is the machine view.
