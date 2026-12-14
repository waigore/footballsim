# Interest constraints

The follow promise's named invariants. The machine view is
`data/interest_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

A save keeps one shortlist of followed clubs. It is not split by competition,
so a followed club's league, cup, supercup and UEFA ties all inherit the watch
default. A new tie defaults to Watch, but the player can still choose Auto for
one fixture or for the whole club, and that choice sticks.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-INT-01 | One interest shortlist covers every competition: leagues, domestic cups and supercups, and UEFA all read the same club set. | A |
| C-INT-02 | A followed club's unplayed tie defaults to Watch unless the player chose Auto for that fixture or every followed side's watch preference is Auto; if either followed side prefers Watch, the tie is Watch. | A, B, C |
| C-INT-03 | After any mid-season pending-fixture install, interest has re-synced before Continue can auto-sim. | A, B |
| C-INT-04 | Auto advance is stored as on or off; every followed club carries alert settings and no unfollowed club does. | A, B |
| C-INT-05 | An active Auto advance run never passes an unplayed Watch fixture or an unviewed followed event before the clock. | A, B |
| C-INT-06 | Every interest event carries a valid viewed mark and names a kind and club, so viewed events never re-stop Auto advance. | A, B |
| C-INT-07 | A cooperative STOP lands on a clean day: no fixture before the clock is unplayed. | A, B |
| C-INT-08 | A complete season leaves no fixture unplayed, so Auto advance can only stop on the Podium. | A, B |

## Checker

```bash
python tools/constraints/check.py --check --print-summary
python tools/constraints/check.py --plants --print-summary
python tools/constraints/check.py --oracle scripts/sim/league/interest_constraints.gd
python tools/constraints/check.py --alloy tools/formal/interest/model.als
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
