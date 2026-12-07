# Conditions constraints

One conditions value per fixture, read by both scoreline paths. The ladder and
climate mix live in `data/conditions_constraints.json` beside the predicates;
the machine view is that file and `data/conditions_constraints.md` is its
offline mirror.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-COND-01", "text": "…", "tiers": ["A", "B"], "scope": "resolver",
    "owner": "conditions"}
 ],
 "conditions": {"ladder": {"clear": 1.0}, "climate": {"clear": 60}}}
```

`FixtureConditions.of(seed, fixture_key, kickoff)` is a pure function of the
save seed, the fixture id and the kickoff date. It returns
`{weather, home, away, total}`; the season never moves `total`. Snow only rolls
for December–February kickoffs.

## Paths

| Path | Entry |
|------|-------|
| League, UEFA phase | `LeagueSeasonSim.fixture` |
| Cups, UEFA knockout | `LeagueCupTie._model` |
| Play-offs, Relegation, Segunda, Serie B | each tie resolver |
| Watched match | `LeagueSeasonWatch.conditions` → `bench_rules["conditions"]` |

The neutral flatten stays in `LeagueCupTie.neutral_modifiers` and merges into
the same value. The engine's `_calibrate_finishing` multiplies each side's
`xg_form` by the weather, side and total factors; the physical carriers
(pass/shot spread, speed, keeper parry) are one term per rung.

## Checker

```bash
python tools/constraints/check_conditions_constraints.py --check --print-summary
python tools/constraints/check_conditions_constraints.py --oracle scripts/sim/shared/conditions_constraints.gd
```

## For agents

- Resolver: `scripts/sim/shared/fixture_conditions.gd`.
- Runtime oracle: `scripts/sim/shared/conditions_constraints.gd`; enabled in
  tests, called from the resolver and the engine calibration.
- Tier A/B: `tests/test_conditions_constraints.gd`.
- Envelope: `tools/sim/poisson_calibrate.gd` runs weather-weighted; the census mixes
  the ladder and compares dispersion against the grid's λ mixture.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
