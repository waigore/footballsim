# Foul constraints

The foul law's named invariants. The machine view is `data/fouls_constraints.json`;
this page mirrors the wiki page of the same name, so both move in the same change.

A foul is a failed challenge. Its geometry decides whether it denied a goalscoring
opportunity, and that geometry plus where it landed decides the card and the
restart.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FOUL-01 | A last-man foul outside the defender's own box always writes a straight red and a free kick, never a no-card outcome. | A, B, C |
| C-FOUL-02 | A last-man foul inside the defender's own box always books at least a yellow and awards a penalty; a prior yellow becomes a second-yellow red and a send-off. | A, B, C |
| C-FOUL-03 | The covering count for a last-man foul includes the goalkeeper; more than one opponent between the victim and the goal line is never a last-man foul. | A, B, C |
| C-FOUL-04 | A foul that is not a last-man foul never takes the straight-red path; it keeps the ordinary yellow and second-yellow band only. | A, B, C |

## Checker

```bash
python tools/constraints/check_fouls_constraints.py --check --print-summary
python tools/constraints/check_fouls_constraints.py --plants --print-summary
python tools/constraints/check_fouls_constraints.py --oracle scripts/sim/match_engine/fouls_constraints.gd
python tools/constraints/check_fouls_constraints.py --alloy tools/formal/fouls/model.als
```

## For agents

- Registry: `data/fouls_constraints.json`; mirror: this page.
- Tier A: `FoulConstraints.audit(scope, record)` called from the engine's
  `_award_foul`, behind the `FoulConstraints.enabled` test switch.
- Tier B: the seeded corpus in `tests/test_foul_and_handball_constraints.gd`.
- Tier C: `tools/formal/fouls/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
