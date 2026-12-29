# Feeder network constraints

Club links and their named invariants. The machine view is
`data/feeder_network_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

A club link joins a parent club to a feeder club as a multi-club group, a
strategic affiliation or a scouting pact. Affiliations pay an annual retainer
from parent to feeder at the season rollover, grant the parent a first option
in transfer wars for the feeder's players, and may raise the pair loan cap up
to four. God mode forges, edits and ends links. Sell-on clauses on upward
sales pay the original feeder on resale, and years spent in a stepping-stone
association can earn a player that association's passport. A buy-and-loan-back
signs a young player and lends him straight back to the seller in one commit.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FEED-01 | Club links are well formed: no active link joins a club to itself, no two active links join the same pair of clubs in either direction, and the active affiliation links form no cycle, so no retainer loop exists. | A, B, C |
| C-FEED-02 | Affiliation retainers conserve cash: within one season each affiliated pair posts at most one affiliation retainer, as exactly one debit on the parent and one equal credit on the feeder, so the affiliation rows of every pair and season sum to zero. | A, B, C |
| C-FEED-03 | Buy-and-loan-back is atomic: every loan-back record sits on a signed permanent sale and a return loan for the same player from the buyer back to the seller; while that loan is active the player is at the seller and holds exactly one active contract, with the buyer; and no signed sale that asked for a loan-back is left without its record, so a rolled-back commit leaves neither half behind. | A, B, C |
| C-FEED-04 | Linked loans stay inside their ceilings: the active loans between a linked pair in a season never exceed the link's max_pair_loans (or the default pair cap when the link sets none), the link ceiling never exceeds four, and no club in a linked pair holds more active loans in or out than the global cap_in and cap_out. | A, B |
| C-FEED-05 | Sell-on cascades pay the original feeder: every sell-on payout on a resale is paid by the selling club to the club that sold the player to it under the most recent sell-on clause, the debit and credit of each payout sum to zero, and the payee is never the seller or the buyer of the resale, so no club pays itself. | A, B |
| C-FEED-06 | Residency exemptions flip only on the clock: a player's residency record is granted if and only if its counted days at the check date reach the published threshold for that association and nationality, a grant is dated on the check that crossed it and names the granted nationality, and the same history replayed gives the same record. | A, B |
| C-FEED-07 | Autonomous links obey their limits: every active AI-made club link (origin ai) joins clubs not in the same division when both are in the same country (the parent must be in a higher division), has a parent whose reputation is at least the configured minimum gap above its feeder, and does not re-join a pair whose previous AI link ended inside the cooldown window; and every club's active AI links never push it above two links as parent or one link as feeder, counting pre-existing seeded or god links toward those caps and never ending them to meet a cap. | A, B, C |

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
- `C-FEED-02` and `C-FEED-05` cite `C-MONEY-04` (owner `market`) for per-payment parity.
- `C-FEED-03`, `C-FEED-05` and `C-FEED-06` are checked by `FeederPipelineChecks`.
