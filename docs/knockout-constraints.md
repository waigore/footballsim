# Knockout constraints

The watched decider's named invariants live in
`data/knockout_constraints.json`; the prose mirror is
`data/knockout_constraints.md`.

A watched cup or UEFA tie is one game. The round's own rule decides whether the
deciding leg plays extra time or takes kicks at ninety; the engine owns the
score, the extra-time goals, the shootout and the winner; and the season records
what the player watched instead of drawing the decider again. An auto tie still
settles from the save seed through the same `LeagueShootout` law.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-KO-01 | A decided tie's aggregate is the sum of its played leg scores; no decider goal is drawn a second time. | A, B, C |
| C-KO-02 | A leg plays extra time or kicks only when its round allows it, only in the deciding leg of a level aggregate, and never in a first leg. | A, B |
| C-KO-03 | A deciding leg's fixture row and its tie row name the same 120-minute score, extra-time flag, shootout score and winner. | A |
| C-KO-04 | Takers are the players on the pitch, best first with the keeper last, each once before any repeat, and a short side takes no extra kick. | A, B, C |

## Checker

```bash
python tools/check_knockout_constraints.py --check --print-summary
python tools/check_knockout_constraints.py --plants --print-summary
python tools/check_knockout_constraints.py --oracle scripts/sim/league/knockout_constraints.gd
python tools/check_knockout_constraints.py --alloy tools/formal/knockout/model.als
```

Tier A is `KnockoutConstraints.scan("knockout")`, also registered on
`ConstraintOracles.after("rollover", …)`; the takers law is
`KnockoutConstraints.scan("shootout", state)`, run when a watched tie goes to
kicks. Tier B is
`tests/test_knockout_fuzz.gd`. Tier C is `tools/formal/knockout/`; the broken
variants re-draw a decided result and let the keeper jump the queue.

Do not carry IDs in `.gd` comments; the registry is the machine view.