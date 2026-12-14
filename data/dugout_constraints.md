# Dugout constraints

The dugout tactical loop's named invariants: change cap and patience floor,
no-op purity, momentum isolation, poll and event trigger sanity, one-hop
opponent reaction, and deterministic snapshot round-trips. The machine view is
`data/dugout_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

Momentum stays broadcast and summary only. The 120-second poll reads clock,
score margin, and active outfielder average stamina. Yellow cards never move
the tactics board. A clamped no-op never spends a change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-DUG-01 | At most three changes per side; no change before 15' except `red_against`; patience gap (≥ 420 s) between changes. | A, B |
| C-DUG-02 | A no-op board write never increments `changes`, never updates `last_change`, never emits, and never triggers `react_to`. | A, B |
| C-DUG-03 | Mutating momentum alone never changes a dugout decision for the same seed and state. | A, B |
| C-DUG-04 | Poll inputs are clock, margin, and average outfield stamina; no yellow-card tactics; `goal_for` never drops mentality while trailing. | A, B |
| C-DUG-05 | `react_to` is one hop and never cascades. | A, B |
| C-DUG-06 | Same seed replays the same boards; snapshots keep `reason` on every decision. | A, B |

There is no tier C: the facts are guard inequalities, state-isolation checks
and single-step call contracts, so an Alloy model would only restate the oracle.

## Checker

```bash
python tools/constraints/check.py --domain dugout --check --print-summary
python tools/constraints/check.py --domain dugout --plants --print-summary
python tools/constraints/check.py --domain dugout --oracle scripts/sim/match_engine/dugout_constraints.gd
```

Tier A is `DugoutConstraints.audit`, behind the test-only `enabled` switch.
Tier B is `tests/test_dugout_constraints.gd` plant drive and seeded replays.

## For agents

- Registry: `data/dugout_constraints.json`; mirror: this page.
- Plants: `data/dugout_plants.json`.
- Oracle: `scripts/sim/match_engine/dugout_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
