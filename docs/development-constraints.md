# Development constraints

Development/academy invariants. Machine view
`data/development_constraints.json`; mirror `data/development_constraints.md`.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-DEV-01 | The monthly tick is deterministic for a fixed state, seed and month key, and a repeat month key is a no-op. | A, B, C |
| C-DEV-02 | Every sub-stat stays an integer in 1..99, outfield gloves stay frozen, and no upward tick passes the stored ceiling. | A, B, C |
| C-DEV-03 | Stored face bars and overall equal `FCRatings.card` after every tick. | A, B |
| C-DEV-04 | Peak ages and club grades sit inside their bands, and the 34 sub-stats partition into five families. | A, B, C |
| C-DEV-05 | No academy player touches a senior XI, squad, registration, 25 slot, contract or shortlist. | A, B, C |
| C-DEV-06 | Promotion flips membership atomically once, with a contract and registration, and refuses a re-promotion. | A, B, C |
| C-DEV-07 | Youth intake writes academy staging, homegrown provenance and a development row, with no senior paperwork, and intake names match the nation's profile without clashing with the club's manager. | A, B, C |
| C-DEV-08 | Four deterministic example curves stay identical across calls, use valid peak ages/club grades, keep 34 integer sub-stats in 1..99 with gloves frozen and under the archetype ceiling, and match `FCRatings.card` for every plotted overall. | A, B |
| C-DEV-09 | The development projection emits the unstepped starting sub-stats, then matches 12 noiseless monthly ticks per year; free agents never grow before peak, never receive mentoring and decline at `FREE_AGENT_DOWN`; projected cards round half-up in 1..99 with gloves frozen and stored international reputation. | A, B |
| C-DEV-10 | Active non-stub Full clubs with academy intake have seeded `club_academy` grades in 1..5; intake overalls match derived sub-stats with no overshoot inside the grade/reputation 40..80 band; potential sits in `base_ovr..99` on the skewed curve for seeded inputs; cohort 90+/95+ shares keep the rarity envelope and South American youth sit modestly above neutral without an 80+ floor. | A, B |
| C-DEV-11 | AI promotions are 17+ and clear merit (17 at median, 18+ within 2), shortage (under 16 seniors or GK 2 / DEF 5 / MID 4 / ATT 3) within 6 with live counts, or a matchday emergency; monthly cap 2, god 16+ and age-21 graduation intact. | A, B |
| C-DEV-12 | Fast development is idempotent per (cycle, played_index), deterministic, keeps 1..99 sub-stats with gloves frozen and steps inside the effective ceiling, matches `FCRatings.card` half-up, and keeps C-DEV-01..08 green through FULL/FAST/FULL round-trips. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain development --check --print-summary
python tools/constraints/check.py --domain development --plants --print-summary
python tools/constraints/check.py --domain development --oracle scripts/sim/development/development_constraints.gd
```

`DevelopmentTick.month` scans `tick`, `promote` for `C-DEV-11`;
`ConstraintOracles` runs `world`, `projection` on `rollover`. Corpus:
`data/development_plants.json`.

Tier C is `tools/formal/development/model.als`, broken variants in
`tools/formal/development/broken/`. C-DEV-03 stays A + B; C-DEV-08..11 Tier C
checks are unblocked (`#2474`/`#3016`/`#3114`/`#3115` closed) but unwritten
([`deferred.md`](deferred.md) rank 3). Run
`python tools/formal/alloy_check.py --model tools/formal/development/model.als
--broken-from data/development_plants.json`.

No predicate IDs in `.gd` comments; registry is the machine view.
