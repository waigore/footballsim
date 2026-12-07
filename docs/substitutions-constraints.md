# Substitutions constraints

The bench, change and window budget's named invariants live in
`data/substitutions_constraints.json`; the prose mirror is
`data/substitutions_constraints.md`.

`MatchBenchRules` reads the competition rules and the round override; the match
engine holds the live counters. The oracle audits the counters at kickoff, full
time and the extra-time grant.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SUB-01 | The named bench never exceeds the competition's named cap. | A |
| C-SUB-02 | Changes never exceed the change limit and subs_left is never negative. | A |
| C-SUB-03 | Windows never exceed the window limit; two changes at one stoppage share one window; half-time and extra-time breaks are free. | A, C |
| C-SUB-04 | An injury substitution spends one change and one window; with either exhausted the injured player leaves and the side plays short. | A |
| C-SUB-05 | The extra-time grant applies only when extra time begins and matches the competition block; emergency keeper spends a change not a window; no concussion extra. | A, C |

## Checker

```bash
python tools/constraints/check_substitutions_constraints.py --check --print-summary
python tools/constraints/check_substitutions_constraints.py --plants --print-summary
python tools/constraints/check_substitutions_constraints.py --oracle scripts/sim/match_engine/substitutions_constraints.gd
python tools/constraints/check_substitutions_constraints.py --alloy tools/formal/substitutions/model.als
```

Tier C is `tools/formal/substitutions/`. The engine calls
`SubstitutionsConstraints.audit` and never aborts a match in release.

Do not carry IDs in `.gd` comments; the registry is the machine view.
