# Handball constraints

The handball law's named invariants. The machine view is
`data/handball_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

Handball is an arm stopping a shot in flight. Where the offence lands decides
the restart and the card; the keeper is exempt in his own area.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-HANDBALL-01 | Every handball inside the defender's own penalty area awards a penalty placed on the penalty mark, never at the point of contact. | A, B, C |
| C-HANDBALL-02 | Every box handball books the offender: a yellow, or a second yellow send-off when already booked; a handball outside the box never books. | A, B, C |
| C-HANDBALL-03 | A goalkeeper is never the offender of a handball in his own area: his handling there is never punished and never booked. | A, B, C |

## Checker

```bash
python tools/constraints/check_handball_constraints.py --check --print-summary
python tools/constraints/check_handball_constraints.py --plants --print-summary
python tools/constraints/check_handball_constraints.py --oracle scripts/sim/match_engine/handball_constraints.gd
python tools/constraints/check_handball_constraints.py --alloy tools/formal/handball/model.als
```

## For agents

- Registry: `data/handball_constraints.json`; mirror: this page.
- Tier A: `HandballConstraints.audit(scope, record)` called from the engine's
  `_award_handball`, behind the `HandballConstraints.enabled` test switch.
- Tier B: the seeded corpus in `tests/test_foul_and_handball_constraints.gd`.
- Tier C: `tools/formal/handball/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
