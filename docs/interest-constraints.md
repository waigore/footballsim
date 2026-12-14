# Interest constraints

The follow promise's named invariants live in
`data/interest_constraints.json`; the prose mirror is
`data/interest_constraints.md`.

A save keeps one shortlist of followed clubs. It is not split by competition,
so a followed club's league, cup, supercup and UEFA ties all inherit the watch
default. A new tie defaults to Watch, but the player can choose Auto for one
fixture or for the whole club, and that choice sticks through a re-sync. When
the sim installs new pending fixtures mid-season — a cup round draw, a UEFA
knockout or play-off install, the UEFA league phase, or any other mid-season
fixture write — interest re-syncs in that same step, so a followed club's new
ties land on Watch before Continue can auto-sim them.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-INT-01 | One interest shortlist covers every competition. | A |
| C-INT-02 | A followed club's unplayed tie defaults to Watch unless the player chose Auto for that fixture or every followed side's watch preference is Auto; if either followed side prefers Watch, the tie is Watch. | A, B, C |
| C-INT-03 | After any mid-season pending-fixture install, interest has re-synced before Continue can auto-sim. | A, B |
| C-INT-04 | Auto advance is stored as on or off; every followed club carries alert settings and no unfollowed club does. | A, B |
| C-INT-05 | An active Auto advance run never passes an unplayed Watch fixture or an unviewed followed event before the clock. | A, B |
| C-INT-06 | Every interest event carries a valid viewed mark and names a kind and club, so viewed events never re-stop Auto advance. | A, B |
| C-INT-07 | A cooperative STOP lands on a clean day: no fixture before the clock is unplayed. | A, B |
| C-INT-08 | A complete season leaves no fixture unplayed, so Auto advance can only stop on the Podium. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain interest --check --print-summary
python tools/constraints/check.py --domain interest --plants --print-summary
python tools/constraints/check.py --domain interest --oracle scripts/sim/league/interest_constraints.gd
python tools/constraints/check.py --domain interest --alloy tools/formal/interest/model.als
```

Tier A is `InterestConstraints.scan("interest")`, also registered on
`ConstraintOracles.after("rollover", …)`. `LeagueInterest.resync()` runs inside
every fixture install and on mark, boot and rollover. Tier B is the seeded
fuzz tail of `tests/test_interest_constraints.gd`. Tier C is `tools/formal/interest/`; the broken
variant drops a followed fixture back to Auto.

Do not carry IDs in `.gd` comments; the registry is the machine view.
