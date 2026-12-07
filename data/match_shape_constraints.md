# Match shape constraints

The out-of-possession block's named invariants: how `line` and `press` read
into a held defensive line, a dynamic press budget with one cover. The machine
view is `data/match_shape_constraints.json`; this page mirrors the wiki page of
the same name, so both move in the same change.

Depths are metres from the side's own goal line, 0 at that goal and 105 at the
opponent's. The block holds a line; a dynamic budget of one or two presses; one
covers; the box is the only place it collapses.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SHAPE-01 | The back line holds 8 + 34 x line metres (clamped to 2-45), moves 7-10 m per 0.25 step of line, and a higher line never holds lower. | A, B |
| C-SHAPE-02 | Against an owned ball outside the box, the outfielders sent to press stay within the live press budget (one low, two on a trigger or high press away from the own third) and never exceed two. | A, B |
| C-SHAPE-03 | A body other than a presser sent goal-side of the ball targets the ball-to-goal line, 2-12 m goal-side and 2 m off the carrier; a high press or opponent build-up may shade a lateral outlet instead, still 2 m clear. | A, B |
| C-SHAPE-04 | Every back who is not a presser or the cover targets a depth within 3 m of the held line, marking included. | A, B |
| C-SHAPE-05 | With the ball in the defensive third the held line stays at least 3 m goal-side of the ball. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |

There is no tier C: each fact is a single-tick inequality on the shape output,
so an Alloy model would only restate the oracle.

## Checker

```bash
python tools/constraints/check_match_shape_constraints.py --check --print-summary
python tools/constraints/check_match_shape_constraints.py --plants --print-summary
python tools/constraints/check_match_shape_constraints.py --oracle scripts/sim/match_engine/match_shape_constraints.gd
```

Tier A is `MatchShapeConstraints.audit(engine, "shape")`, dispatched from the
shape pass in open play and from a restart, behind the same test-only `enabled`
switch as `match_phase_constraints.gd`, never aborting a release match.

## For agents

- Registry: `data/match_shape_constraints.json`; mirror: this page.
- The marking band is `C-MARK-01`; it is cited, not restated.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
