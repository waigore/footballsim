# Fixtures constraints

Schedule integrity's named invariants. The machine view is
`data/fixtures_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

`C-FIX-02` is save-wide: every fixture the save holds, across every active
competition, is in scope. The `league_fixture` table is keyed by `id` alone, so
nothing in the schema enforces it; the oracle does.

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

## For agents

- Registry: `data/fixtures_constraints.json`; mirror: this page.
- Tier A: `FixturesConstraints.scan("fixtures")` after fixture install and
  after a cup or UEFA draw.
- Tier C: `tools/formal/fixtures/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
