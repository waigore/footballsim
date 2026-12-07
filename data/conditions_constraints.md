# Conditions constraints

Weather and the modifier pair are one per fixture and priced by both scoreline
paths. The machine view is `data/conditions_constraints.json`; this page is its
offline mirror, so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-COND-01 | One resolver: every shipped auto caller and the watched path build their model or engine from the same fixture conditions value, no shipped caller passes a weather literal, and the season sets total to 1.0. | A, B |
| C-COND-02 | Purity: the conditions are a function of the save seed, fixture id and kickoff date only, so replaying a save settles every fixture at the same weather and the same multipliers. | A, B |
| C-COND-03 | Same fixture, same price: a watched fixture and the auto replay of it use the same weather and the same neutral flatten. | A, B |
| C-COND-04 | One factor: the live engine's displayed xG per side and the Poisson lambda per side carry the same weather and modifier factor. | A, B |
| C-COND-05 | Envelope: with the shipped climate mix on, a sampled season stays inside every envelope band and the pre-tune 1X2 drift gate. | A, B |
| C-COND-06 | Variance: for every rung in the shipped ladder, the census dispersion against the grid's lambda mixture and the mean goals versus mean displayed xG stay inside the CensusLib bands. | A, B |

## Ladder and climate

The ladder and the climate mix live in the registry beside the predicates
(`conditions.ladder`, `conditions.climate`). The mix starts at clear 60, cloudy
24, rain 11, wind 4, snow 1; snow only rolls for December–February kickoffs.
Physical carriers (pass and shot spread, speed, keeper parry) live under
`conditions.physical`; they never carry the goal rate on their own.

## Checker

```bash
python tools/constraints/check_conditions_constraints.py --check --print-summary
python tools/constraints/check_conditions_constraints.py --oracle scripts/sim/shared/conditions_constraints.gd
```

Tier C here is the registry and prose lint run by `--check`; there is no Alloy
geometry, so the predicates carry A and B and the CI job runs the checker.

## For agents

- Resolver: `scripts/sim/shared/fixture_conditions.gd`.
- Runtime oracle: `scripts/sim/shared/conditions_constraints.gd`, called from
  the resolver and the engine's finishing calibration, behind
  `ConditionsConstraints.enabled`.
- Tier A/B: `tests/test_conditions_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
