# Substitutions constraints

The bench, change and window budget's named invariants. The machine view is
`data/substitutions_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

The counter model is `MatchBenchRules` (competition rules plus the round's
override) and the live counters in the match engine. A drift between them
grants an illegal sixth change or an extra-time change when extra time never
began.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SUB-01 | The named bench never exceeds the competition's named cap. | A |
| C-SUB-02 | Changes never exceed the change limit and subs_left is never negative. | A |
| C-SUB-03 | Windows never exceed the window limit; two changes at one stoppage share one window; half-time and extra-time breaks are free. | A, C |
| C-SUB-04 | An injury substitution spends one change and one window; with either exhausted the injured player leaves and the side plays short. | A |
| C-SUB-05 | The extra-time grant applies only when extra time begins and its size matches the competition block; emergency keeper spends a change not a window; no concussion extra. | A, C |
| C-SUB-06 | At kick-off and after every removal each side holds exactly one body in the keeper slot; a side is never left with an unguarded goal. | A, C |
| C-SUB-07 | A stand-in promotion spends neither a change nor a window and leaves both counters unchanged; a bench keeper coming on spends one change and no window. | A, C |

## Checker

```bash
python tools/constraints/check_substitutions_constraints.py --check --print-summary
python tools/constraints/check_substitutions_constraints.py --plants --print-summary
python tools/constraints/check_substitutions_constraints.py --oracle scripts/sim/match_engine/substitutions_constraints.gd
python tools/constraints/check_substitutions_constraints.py --alloy tools/formal/substitutions/model.als
```

## For agents

- Registry: `data/substitutions_constraints.json`; mirror: this page.
- Tier A: `SubstitutionsConstraints.audit(scope, state)` at kickoff, full time,
  the extra-time grant and every keeper cover.
- Tier C: `tools/formal/substitutions/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
