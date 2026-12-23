# Feeder network constraints

Club links and their named invariants. The machine view is
`data/feeder_network_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

A club link joins a parent club to a feeder club as a multi-club group, a
strategic affiliation or a scouting pact. Affiliations pay an annual retainer
from parent to feeder at the season rollover, grant the parent a first option
in transfer wars for the feeder's players, and may raise the pair loan cap up
to four. God mode forges, edits and ends links.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FEED-01 | Club links are well formed: no active link joins a club to itself, no two active links join the same pair of clubs in either direction, and the active affiliation links form no cycle, so no retainer loop exists. | A, B, C |
| C-FEED-02 | Affiliation retainers conserve cash: within one season each affiliated pair posts at most one affiliation retainer, as exactly one debit on the parent and one equal credit on the feeder, so the affiliation rows of every pair and season sum to zero. | A, B, C |
| C-FEED-04 | Linked loans stay inside their ceilings: the active loans between a linked pair in a season never exceed the link's max_pair_loans (or the default pair cap when the link sets none), the link ceiling never exceeds four, and no club in a linked pair holds more active loans in or out than the global cap_in and cap_out. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain feeder-network --check --print-summary
python tools/constraints/check.py --domain feeder-network --plants --print-summary
python tools/constraints/check.py --domain feeder-network --alloy tools/formal/feeder_network/model.als
python tools/constraints/check.py --domain feeder-network --oracle scripts/sim/market/feeder_network_constraints.gd
```

## For agents

- Registry: `data/feeder_network_constraints.json`; mirror: this page.
- Tier A: `FeederNetworkConstraints.scan("network")`, run after each rollover.
- Tier B: the seeded fuzz in `tests/test_feeder_network_constraints.gd`.
- Tier C: `tools/formal/feeder_network/model.als` and its broken variants.
- `C-FEED-02` cites `C-MONEY-04` (owner `market`) for per-payment parity.
