# Match movement constraints

The shared movement invariants for both sides of the ball: how a side's
formation splits into lines, how many bodies run, how the rest-defence floor
holds, and when a proactive run commits onside. The machine view is
`data/match_movement_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

Depths are metres from the side's own goal line, 0 at that goal and 105 at the
opponent's. Base x is the kickoff slot's own-goal-relative depth, so formation
lines cluster the same way home and away.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-MOVE-01 | A side's outfield splits into at least two coherent formation lines by base x, so all twelve formations cluster into back, midfield and front groups rather than one flat row. | A, B |
| C-MOVE-02 | At most three attacking outfielders carry a proactive run (behind, check, overlap, box crash) at once, counted apart from pass reception. | A, B |
| C-MOVE-03 | With the ball in a side's attacking third, at least two of its outfielders stay behind the ball's depth. | A, B |
| C-MOVE-04 | A proactive run commits onside: its target never passes the offside line at the moment of the run. | A, B |
| C-MOVE-05 | The out-of-possession block centroid shifts toward the ball's side and its width stays inside the frozen compact-block band. | - |
| C-MOVE-06 | Inter-line stagger and total block length stay inside the frozen vertical-compactness band across all twelve formations. | - |
| C-MOVE-07 | Attacking lateral span tracks the width lever inside its band while the rest-defence shelf keeps three bodies behind the ball in open play. | - |
| C-MOVE-08 | Proactive run rate and active-runner presence stay inside the frozen run-economy band without burning stamina. | - |
| C-MOVE-09 | An open support pocket and an open progressive option appear at the frozen baseline rates, with a two-and-a-half metre clearance. | - |
| C-MOVE-10 | A usable share of proactive runs receives the pass within three seconds, so carriers actually use the runs. | - |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |

The four hard facts are single-pass structural checks on the shape and run
state, so they ride the runtime oracle. The six band facts are windowed
population metrics: they need a live seed bank over several minutes of play,
so they are proven by the frozen in-repo hills evaluator and are deferred here
until it lands (C-MOVE-05/06 with #1149, C-MOVE-07..10 with the in-possession
work). Movement that stays inside every frozen band and passes the hard gates
is accepted in CI; a climb is only needed when a result falls outside a band.

## Checker

```bash
python tools/constraints/check_match_movement_constraints.py --check --print-summary
python tools/constraints/check_match_movement_constraints.py --plants --print-summary
python tools/constraints/check_match_movement_constraints.py --oracle scripts/sim/match_engine/match_movement_constraints.gd
```

Tier A is `MatchMovementConstraints.audit(engine, "open")`, dispatched beside
the shape audit in open play, behind the same test-only `enabled` switch as
`match_shape_constraints.gd`, never aborting a release match.

## For agents

- Registry: `data/match_movement_constraints.json`; mirror: this page.
- The flat-line band is `C-SHAPE-04`; it is cited, not restated.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
