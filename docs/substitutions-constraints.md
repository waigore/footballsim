# Substitutions constraints

The bench, change and window budget's named invariants live in
`data/substitutions_constraints.json`; the prose mirror is
`data/substitutions_constraints.md`.

`MatchBenchRules` reads the competition rules and the round override; the match
engine holds the live counters. The oracle audits the counters at kickoff, full
time and the extra-time grant, and each bench pick and knock on its own scope.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SUB-01 | The named bench never exceeds the competition's named cap. | A |
| C-SUB-02 | Changes never exceed the change limit and subs_left is never negative. | A |
| C-SUB-03 | Windows never exceed the window limit; two changes at one stoppage share one window; half-time and extra-time breaks are free. | A, C |
| C-SUB-04 | An injury substitution spends one change and one window only when a body actually comes on; each open-play knock consumes its own stoppage; a missing job group never forces playing short while an outfielder is unused and a change and a window or free break remain; an injured keeper uses the window-exempt keeper cover path. | A |
| C-SUB-05 | The extra-time grant applies only when extra time begins and matches the competition block; emergency keeper spends a change not a window; no concussion extra. | A, C |
| C-SUB-06 | At kick-off and after every removal each side holds exactly one body in the keeper slot; a side is never left with an unguarded goal. | A, C |
| C-SUB-07 | A stand-in promotion spends neither a change nor a window and leaves both counters unchanged; a bench keeper coming on spends one change and no window. | A, C |
| C-SUB-08 | A bench pick is the highest condition-adjusted unused body in the injured player's job group, else the best unused outfield body; ties break by shirt number then bench order; nobody who already appeared is picked again. | A, B, C |
| C-SUB-09 | A fatigue injury rolls only in open play and never selects the keeper slot; a foul injury targets the fouled player. | A, B, C |
| C-SUB-10 | Every substitute enters at his own carried condition clamped to 0.25–1.0, never fresh unless carried condition is 1.0. | A, B, C |
| C-SUB-11 | A tired-legs change takes off the highest-need outfielder; need at or below 0.10 makes no change. | A, B, C |
| C-SUB-12 | No tired-legs change before 2700 s or at a new stoppage within 200 s of the last substitution stoppage (same-stoppage changes share one window and breaks exempt); roll capped at 0.85. | A, B, C |

## Checker

```bash
python tools/constraints/check.py --domain substitutions --check --print-summary
python tools/constraints/check.py --domain substitutions --plants --print-summary
python tools/constraints/check.py --domain substitutions --oracle scripts/sim/match_engine/substitutions_constraints.gd
python tools/constraints/check.py --domain substitutions --alloy tools/formal/substitutions/model.als
```

Tier C is `tools/formal/substitutions/`. The engine calls
`SubstitutionsConstraints.audit` and never aborts a match in release.

Do not carry IDs in `.gd` comments; the registry is the machine view.
