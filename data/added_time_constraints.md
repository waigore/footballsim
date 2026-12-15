# Added time constraints

The added-time credit catalog's named invariants. The machine view is
`data/added_time_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

After 2022 a referee measures the named delays and credits each interruption
once; routine restarts do not move the board. A held throw-in, goal kick,
corner or free kick credits once at a 2.4 s hold before the half's board is
posted, unless that stoppage already credited through a card, injury or
substitution.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-ADDED-01 | Every stoppage credit comes from the post-2022 catalog (goal celebrations, injuries, cards, substitutions and significant restart delays); routine throw-ins, corners, free kicks, goal kicks and kick-offs never credit on their own. | A, B, C |
| C-ADDED-02 | A booked foul (card plus free kick or penalty) awards exactly one credit for that interruption. | A, B, C |
| C-ADDED-03 | Every injury that removes or replaces a player awards exactly one credit. | A, B, C |
| C-ADDED-04 | A goal awards one credit and the following kick-off awards none. | A, B, C |
| C-ADDED-05 | A substitution that delays play awards exactly one credit and does not double-count the same interruption's card or injury credit. | A, B, C |
| C-ADDED-06 | Each half's board uses that half's credit count with the published base, random band and cap; the tally resets at half-time. | A, B, C |
| C-ADDED-07 | A held throw-in, goal kick, corner or free kick earns exactly one significant-restart credit if and only if, before that half's board is posted, its hold reaches 2.4 s and the stoppage has not already earned a catalog credit; sub-threshold holds, already-credited stoppages, post-board or extra-time holds, kick-offs and penalties earn none, and no restart credits more than once. | A, B, C |

## Checker

```bash
python tools/constraints/check.py --check --print-summary
python tools/constraints/check.py --plants --print-summary
python tools/constraints/check.py --oracle scripts/sim/match_engine/added_time_constraints.gd
python tools/constraints/check.py --alloy tools/formal/added_time/model.als
```

## For agents

- Registry: `data/added_time_constraints.json`; mirror: this page.
- Tier A: `AddedTimeConstraints.audit(scope, record)` called from the engine's
  `_credit_stoppage` and its two half-board builders, behind the
  `AddedTimeConstraints.enabled` test switch.
- Tier B: `tests/test_added_time_fuzz.gd`.
- Tier C: `tools/formal/added_time/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
