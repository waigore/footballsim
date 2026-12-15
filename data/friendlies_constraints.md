# Friendlies constraints

Pre-season friendly rules and their named invariants. The machine view is
`data/friendlies_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

Friendly fixtures are season-owned rows on the shared calendar with competition
kind `friendly`. They never touch the league table, cup-tied records, season
player stats, or discipline. Injuries stay body-scoped so they can carry into
the competitive season. Hosted cups borrow the Audi Cup, classic Emirates Cup,
and International Champions Cup shapes; one hosted cup runs per active
top-flight nation, plus exactly one tour cup of each style.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FRIEND-01 | No club is scheduled for two pre-season friendly fixtures on the same date. | A, B |
| C-FRIEND-02 | Every active-floor club plays between three and five pre-season friendly ties, with a target of four, and friendly cup ties count toward that band. | A, B |
| C-FRIEND-03 | Friendly results never write league table rows, cup-tied appearances, or season player-stats ledger rows. | A, B |
| C-FRIEND-04 | Friendly cards write no discipline row and no suspension, suspensions are not served in friendlies, and injuries stay body-scoped so they may carry into the season. | A, B |
| C-FRIEND-05 | Hosted friendly cups keep their borrowed shape: Audi-style knockout has four clubs with semi-finals then a final and third place, 90 minutes then penalties; Emirates-style mini-table has four clubs playing two games each over two days; ICC-style tour has six to eight clubs on at least two neutral venues playing three games each, 90 minutes then penalties. | A, B |
| C-FRIEND-06 | One-off friendlies are played at a neutral venue and prefer cross-nation opponents when a legal one exists; a multi-nation save pairs at least one cross-nation one-off, while a single-nation save never does. | A, B |
| C-FRIEND-07 | No friendly fixture is scheduled on a domestic supercup date or on or after matchweek one for either participating club. | A, B |
| C-FRIEND-08 | Every active top-flight nation installs at least one hosted friendly cup and exactly one tour cup of each borrowed style runs each season. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain friendlies --check --print-summary
python tools/constraints/check.py --domain friendlies --plants --print-summary
python tools/constraints/check.py --domain friendlies --oracle scripts/sim/league/friendlies_constraints.gd
```

## For agents

- Registry: `data/friendlies_constraints.json`; mirror: this page.
- Tier A: `FriendliesConstraints.scan("friendlies")` over the save.
- Tier B: `tests/test_friendlies_constraints.gd` and `tests/test_friendlies_fuzz.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
