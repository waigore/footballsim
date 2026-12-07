# Interest constraints

The follow promise's named invariants. The machine view is
`data/interest_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

A save keeps one shortlist of followed clubs. It is not split by competition,
so a followed club's league, cup, supercup and UEFA ties all inherit the watch
flag. That is the whole point of the rule: a cup night can never auto-sim
behind the player's back.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-INT-01 | One interest shortlist covers every competition: leagues, domestic cups and supercups, and UEFA all read the same club set. | A |
| C-INT-02 | Every unplayed fixture that involves a followed club is Watch. | A, B, C |
| C-INT-03 | After any mid-season pending-fixture install, interest has re-synced before Continue can auto-sim. | A, B |

## Checker

```bash
python tools/constraints/check_interest_constraints.py --check --print-summary
python tools/constraints/check_interest_constraints.py --plants --print-summary
python tools/constraints/check_interest_constraints.py --oracle scripts/sim/league/interest_constraints.gd
python tools/constraints/check_interest_constraints.py --alloy tools/formal/interest/model.als
```

Tier A runs through `ConstraintOracles.after("rollover", …)` and can be scanned
on demand. `LeagueInterest.resync()` runs inside every fixture install and on
mark, boot and rollover, so the install counter is always back at zero before
Continue.

## For agents

- Registry: `data/interest_constraints.json`; mirror: this page.
- Tier A: `InterestConstraints.scan("interest")`.
- Tier B: the fuzz tail of `tests/test_interest_constraints.gd`.
- Tier C: `tools/formal/interest/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
