# Development constraints

The player-development and academy invariants. The machine view is
`data/development_constraints.json`; `data/development_constraints.md` mirrors
the wiki page of the same name.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-DEV-01 | The monthly tick is deterministic for a fixed state, seed and month key, and a repeat month key is a no-op. | A, B |
| C-DEV-02 | Every sub-stat stays an integer in 1..99, outfield gloves stay frozen, and no upward tick passes the stored ceiling. | A, B |
| C-DEV-03 | Stored face bars and overall equal `FCRatings.card` after every tick. | A, B |
| C-DEV-04 | Peak ages and club grades sit inside their bands, and the 34 sub-stats partition into five families. | A, B |
| C-DEV-05 | No academy player touches a senior XI, squad, registration, 25 slot, contract or shortlist. | A, B |
| C-DEV-06 | Promotion flips membership atomically once, with a contract and registration, and refuses a re-promotion. | A, B |
| C-DEV-07 | Youth intake writes academy staging, homegrown provenance and a development row, with no senior paperwork. | A, B |

## Checker

```bash
python tools/constraints/check_development_constraints.py --check --print-summary
python tools/constraints/check_development_constraints.py --plants --print-summary
python tools/constraints/check_development_constraints.py --oracle scripts/sim/development/development_constraints.gd
```

`DevelopmentTick.month` scans `tick` and `promote` after every month;
`ConstraintOracles` runs `world` on `rollover`. The seeded corpus is
`data/development_plants.json`; it holds a must-miss control. Tier C (Alloy) is
deferred; no model is declared.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
