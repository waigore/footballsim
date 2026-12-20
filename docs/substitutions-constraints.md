# Substitutions constraints

The bench, change and window invariants live in
`data/substitutions_constraints.json`; `data/substitutions_constraints.md`
mirrors them. `MatchBenchRules` reads competition rules and round overrides;
the engine holds live counters. The oracle audits kickoff, full time, the
extra-time grant, bench picks, knocks, tired legs and manager batches.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SUB-01 | The named bench never exceeds the named cap. | A |
| C-SUB-02 | Changes stay within the limit and `subs_left` never goes negative. | A |
| C-SUB-03 | Windows stay within the limit; changes at one stoppage share one window, even on the final window; breaks are free; each distinct stoppage (restart, goal, open-play red card, open-play injury) advances its token so prior windows cannot be reused. | A, C |
| C-SUB-04 | An injury change spends one change and one window only when a body comes on; each open-play knock gets its own stoppage; a missing job group never forces playing short while an unused outfielder and a window or break remain; an injured keeper uses window-exempt cover. | A |
| C-SUB-05 | Extra-time grants apply only when extra time begins and match the competition block; emergency keeper spends no window; no concussion extra. | A, C |
| C-SUB-06 | Kick-off and every removal leave each side one keeper on the pitch. | A, C |
| C-SUB-07 | A stand-in promotion spends no change or window; a bench keeper spends one change and no window. | A, C |
| C-SUB-08 | A bench pick is the highest condition-adjusted unused body in the job group, else the best unused outfield body; ties break by shirt then bench order; nobody re-enters. | A, B, C |
| C-SUB-09 | A fatigue injury rolls only in open play and never picks the keeper; a foul injury targets the fouled player. | A, B, C |
| C-SUB-10 | Substitutes enter at carried condition clamped to 0.25–1.0, never fresh unless carried condition is 1.0. | A, B, C |
| C-SUB-11 | A tired-legs change takes off the highest-need outfielder; need at or below 0.10 makes no change. | A, B, C |
| C-SUB-12 | No tired-legs change before 2700 s or at a new stoppage within 200 s of the last substitution stoppage (same-stoppage changes share one window; breaks exempt); trigger and follow-on rolls cap at 0.85. | A, B, C |
| C-SUB-13 | The named bench holds only eligible, available non-starters: a short side names an empty bench; no ineligible or unavailable body enters. | A, B, C |
| C-SUB-14 | Ordinary manager batches make at most 3 changes per stoppage or break, follow-on changes meet the 0.24 need floor, and ordinary changes before 4800 s keep 1 substitution in reserve (injury and keeper changes exempt). | A, B, C |

## Checker

```bash
python tools/constraints/check.py --domain substitutions --check --print-summary
python tools/constraints/check.py --domain substitutions --plants --print-summary
python tools/constraints/check.py --domain substitutions --oracle scripts/sim/match_engine/substitutions_constraints.gd
python tools/constraints/check.py --domain substitutions --alloy tools/formal/substitutions/model.als
```

Tier C is `tools/formal/substitutions/`. The engine audits via
`SubstitutionsConstraints.audit`. Keep IDs out of `.gd` comments; the registry
is the machine view.
