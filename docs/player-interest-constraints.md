# Player interest constraints

The player watchlist's named invariants live in
`data/player_interest_constraints.json`; the prose mirror is
`data/player_interest_constraints.md`.

A save keeps one shortlist of starred players beside the club shortlist. It is
not split by competition, and it never touches the club Watch promise: starring
a player changes no `league_fixture.watched` flag. Retiring a starred player
drops them and logs one update row the season brief reads.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PINT-01 | One shortlist of live players. | A, B, C |
| C-PINT-02 | Transfers, loans, recalls, conversions, expiry and promotion/relegation never drop a starred player. | A, B |
| C-PINT-03 | Retiring a starred player removes them in the same step. | A, B |
| C-PINT-04 | Starring never writes `league_fixture.watched`. | A, B |
| C-PINT-05 | Starred rows precede non-starred on every hub band and the digest, every page. | A, B |
| C-PINT-06 | `player_form` bounds, triggers, five-row cap, delete and clear lifecycle. | A, B |
| C-PINT-07 | Every retirement drop logs one update row; none without a starred retirement. | A, B |

## Checker

```bash
python tools/constraints/check_player_interest_constraints.py --check --print-summary
python tools/constraints/check_player_interest_constraints.py --plants --print-summary
python tools/constraints/check_player_interest_constraints.py --oracle scripts/sim/league/player_interest_constraints.gd
python tools/constraints/check_player_interest_constraints.py --alloy tools/formal/player_interest/model.als
```

Tier A is `PlayerInterestConstraints.scan("player_interest")`, also registered
on `ConstraintOracles.after("rollover", …)`. Tier B is the seeded fuzz tail of
`tests/test_player_interest_constraints.gd`. Tier C is
`tools/formal/player_interest/`.

Do not carry IDs in `.gd` comments; the registry is the machine view.
