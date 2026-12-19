# Interest constraints

The follow promise's named invariants live in
`data/interest_constraints.json`; the prose mirror is
`data/interest_constraints.md`.

A save keeps one shortlist of followed clubs across every competition.
Following a club defaults its unplayed ties to Watch, but the player can choose
Auto for one fixture or for the whole club. A per-fixture marker (`unset`,
`watch`, `auto`) records that choice; a re-sync writes the club default only to
`unset` ties. Two followed sides resolve watch-wins. A player bulk (Watch all
or Auto for the club) clears the club's markers and re-applies its preference.
`ADVANCE TO DATE` plays ties without changing Watch flags, markers or
preferences. A mid-season fixture install re-syncs interest before Continue can
auto-sim.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-INT-01 | One interest shortlist covers every competition. | A |
| C-INT-02 | A followed tie defaults to Watch unless every followed side prefers Auto; an explicit Watch or Auto choice wins. ADVANCE TO DATE plays a tie without changing its flag, marker or preference. | A, B, C |
| C-INT-03 | After a mid-season install, interest has re-synced before Continue can auto-sim. | A, B |
| C-INT-04 | Auto advance is on or off; every followed club carries alert settings and no unfollowed club does. | A, B |
| C-INT-05 | Auto advance never passes an unplayed Watch fixture or an unviewed followed event before the clock. | A, B |
| C-INT-06 | Every interest event carries a valid viewed mark and names a kind and club. | A, B |
| C-INT-07 | A cooperative STOP lands on a clean day: no fixture before the clock is unplayed. | A, B |
| C-INT-08 | A complete season leaves no fixture unplayed. | A, B |
| C-INT-09 | A re-sync writes only `unset` ties, so an explicit Watch or Auto survives every re-sync. | A, B |
| C-INT-10 | Two followed sides resolve watch-wins: Watch if either prefers Watch, Auto only when both prefer Auto. | A, B |
| C-INT-11 | A player bulk clears that club's per-fixture choice before the preference re-applies. | B |

## Checker

```bash
python tools/constraints/check.py --domain interest --check --print-summary
python tools/constraints/check.py --domain interest --plants --print-summary
python tools/constraints/check.py --domain interest --oracle scripts/sim/league/interest_constraints.gd
python tools/constraints/check.py --domain interest --alloy tools/formal/interest/model.als
```

Tier A is `InterestConstraints.scan("interest")`, also registered on
`ConstraintOracles.after("rollover", …)`. `LeagueInterest.resync()` runs inside
every install and on mark, boot and rollover. Tier B is the fuzz tail of
`tests/test_interest_constraints.gd`, which also proves marker survival,
watch-wins and bulk resets. Tier C is `tools/formal/interest/`; the broken
variant drops a followed fixture to Auto, and the sanity run sanctions the
ADVANCE TO DATE carve-out.

Do not carry IDs in `.gd` comments; the registry is the machine view.
