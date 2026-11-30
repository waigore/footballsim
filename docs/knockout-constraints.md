# Knockout constraints

The watched knockout tie's decider predicates (`C-KO-*`): the engine owns the
result, the round's own rule picks the decider, one shootout law serves both
paths, and every reading of a decided tie agrees.

| Path | Role |
|------|------|
| `data/knockout_constraints.json` | Machine view |
| `data/knockout_constraints.md` | Prose mirror of the wiki page |
| `data/knockout_plants.json` | Known-defect corpus (incl. a must-miss control) |
| `tools/check_knockout_constraints.py` | Thin CLI over the shared checker |
| `tools/formal/knockout/` | Tier-C Alloy model and broken variants |
| `scripts/sim/league/knockout_constraints.gd` | Runtime oracle |

## Predicates

| ID | Meaning | Tiers |
|----|---------|-------|
| C-KO-01 | A watched deciding leg's recorded score, extra-time goals, shootout score and winner equal the engine's, and no decider is drawn again for that leg. | A, B |
| C-KO-02 | A watched leg plays extra time only when its round's rule allows it for that leg, never in a first leg, and a straight-to-kicks round takes kicks at 90. | A, B |
| C-KO-03 | Every reading of a decided tie names the same 120-minute score, the same shootout score and the same winner. | A, B |
| C-KO-04 | The shootout's takers are the players on the pitch at the final whistle, each takes once before any repeat, the keeper takes only when no outfielder is left, and a short side takes no extra kick. | A, B, C |

## Commands

```bash
python tools/check_knockout_constraints.py --check --print-summary
python tools/check_knockout_constraints.py --plants --print-summary
python tools/check_knockout_constraints.py --oracle scripts/sim/league/knockout_constraints.gd
python tools/check_knockout_constraints.py --alloy tools/formal/knockout/model.als
```

CI runs `knockout-constraints-lint` on tier 1; the Alloy model runs on tier 2.
