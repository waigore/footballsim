# Player interest constraints

The player watchlist's named invariants. The machine view is
`data/player_interest_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

A save keeps one shortlist of starred players beside the club shortlist. It is
not split by competition, and it never touches the club Watch promise: starring
a player changes no `league_fixture.watched` flag.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PINT-01 | One shortlist of live players: every starred id names a player row, no orphan and no retired id. | A, B, C |
| C-PINT-02 | Transfers, loans, recalls, conversions, expiry and promotion/relegation never drop a starred player. | A, B |
| C-PINT-03 | Retiring a starred player removes them in the same step that deletes the player row. | A, B |
| C-PINT-04 | Starring or unstarring never writes `league_fixture.watched` and never touches the club shortlist. | A, B |
| C-PINT-05 | Starred rows precede non-starred rows on every hub band, OPEN FEED and the digest, on every page, preserving peer order; club-only FFP rows never pin. | A, B |
| C-PINT-06 | `player_form` ratings stay in [4.0, 10.0], record on watched and auto settles (incl. synthetic ties) but never on unused bench or forfeit/void, cap at five rows, delete on retirement and clear on rollover (per hemisphere). | A, B |
| C-PINT-07 | Every retirement drop during rollover writes one `player_interest_update` row; zero starred retirements write none. | A, B |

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
`tools/formal/player_interest/`; the broken variants drop the pin order, the
form bounds and the retirement log in turn.

Do not carry IDs in `.gd` comments; the registry is the machine view.
