# Interest constraints

The follow promise's named invariants live in
`data/interest_constraints.json`; the prose mirror is
`data/interest_constraints.md`.

A save keeps one shortlist of followed clubs. It is not split by competition,
so a followed club's league, cup, supercup and UEFA ties all inherit the watch
flag. When the sim installs new pending fixtures mid-season — a cup round draw,
a UEFA knockout or play-off install, the UEFA league phase, or any other
mid-season fixture write — interest re-syncs in that same step, so a followed
club's new ties land on Watch before Continue can auto-sim them.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-INT-01 | One interest shortlist covers every competition. | A |
| C-INT-02 | Every unplayed fixture that involves a followed club is Watch. | A, B, C |
| C-INT-03 | After any mid-season pending-fixture install, interest has re-synced before Continue can auto-sim. | A, B |

## Checker

```bash
python tools/constraints/check_interest_constraints.py --check --print-summary
python tools/constraints/check_interest_constraints.py --plants --print-summary
python tools/constraints/check_interest_constraints.py --oracle scripts/sim/league/interest_constraints.gd
python tools/constraints/check_interest_constraints.py --alloy tools/formal/interest/model.als
```

Tier A is `InterestConstraints.scan("interest")`, also registered on
`ConstraintOracles.after("rollover", …)`. `LeagueInterest.resync()` runs inside
every fixture install and on mark, boot and rollover. Tier B is the seeded
fuzz tail of `tests/test_interest_constraints.gd`. Tier C is `tools/formal/interest/`; the broken
variant drops a followed fixture back to Auto.

Do not carry IDs in `.gd` comments; the registry is the machine view.
