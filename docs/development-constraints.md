# Development constraints

The player-development and academy invariants. The machine view is
`data/development_constraints.json`; `data/development_constraints.md` mirrors
the wiki page of the same name.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-DEV-01 | The monthly tick is deterministic for a fixed state, seed and month key, and a repeat month key is a no-op. | A, B, C |
| C-DEV-02 | Every sub-stat stays an integer in 1..99, outfield gloves stay frozen, and no upward tick passes the stored ceiling. | A, B, C |
| C-DEV-03 | Stored face bars and overall equal `FCRatings.card` after every tick. | A, B |
| C-DEV-04 | Peak ages and club grades sit inside their bands, and the 34 sub-stats partition into five families. | A, B, C |
| C-DEV-05 | No academy player touches a senior XI, squad, registration, 25 slot, contract or shortlist. | A, B, C |
| C-DEV-06 | Promotion flips membership atomically once, with a contract and registration, and refuses a re-promotion. | A, B, C |
| C-DEV-07 | Youth intake writes academy staging, homegrown provenance and a development row, with no senior paperwork. | A, B, C |
| C-DEV-08 | Four deterministic example curves stay identical across calls, use valid peak ages and club grades, keep 34 integer sub-stats in 1..99 with gloves frozen and under the archetype ceiling, and match `FCRatings.card` for every plotted overall. | A, B |
| C-DEV-09 | The development projection emits the unstepped starting sub-stats, then matches 12 noiseless monthly ticks per year; free agents never grow before peak, never receive mentoring and decline at `FREE_AGENT_DOWN`; projected cards round half-up in 1..99 with gloves frozen and stored international reputation. | A, B |
| C-DEV-10 | Every active non-stub Full club with academy intake players has seeded `club_academy` grades in 1..5; intake card overalls match derived sub-stats with zero synthesis overshoot and start inside the club's grade- and reputation-calibrated 40..80 band; stored potential sits in `base_ovr..99` on the skewed curve for seeded grades, seed, id and nationality; deterministic cohorts keep 90+/95+ shares inside the rarity envelope and South American youth modestly above neutral without an 80+ floor. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain development --check --print-summary
python tools/constraints/check.py --domain development --plants --print-summary
python tools/constraints/check.py --domain development --oracle scripts/sim/development/development_constraints.gd
```

`DevelopmentTick.month` scans `tick` and `promote` after every month;
`ConstraintOracles` runs `world` and `projection` on `rollover`, with `world`
invoking the `archetypes`, `projection` and `intake` scopes. The seeded corpus
is `data/development_plants.json`; it holds a must-miss control and five intake
calibration defects.

Tier C is `tools/formal/development/model.als` with one broken variant per
modelled predicate under `tools/formal/development/broken/`. C-DEV-03, C-DEV-08,
C-DEV-09 and C-DEV-10 stay on Tiers A + B: they are numeric identities over
`FCRatings.card`, not structural facts. C-DEV-08's Alloy unblocker is an
`ArchetypeExample` signature in the model; C-DEV-09 follows the same numeric
identity path, and C-DEV-10's Tier C check stays deferred with `#3114` as the
unblocker. Run `python tools/formal/alloy_check.py --model
tools/formal/development/model.als --broken-from data/development_plants.json`.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
