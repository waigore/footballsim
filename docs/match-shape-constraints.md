# Match shape constraints

The out-of-possession block's named invariants: how `line` and `press` read
into a held defensive line, one presser and one cover.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SHAPE-01 | The back line holds 8 + 34 × `line` m, 7–10 m per 0.25 step | A, B |
| C-SHAPE-02 | At most one defending body presses an owned carrier outside the box | A, B |
| C-SHAPE-03 | The cover stands 2–12 m goal-side of the ball, clear of the carrier | A, B |
| C-SHAPE-04 | Every back outside the box holds within 3 m of the held line | A, B |
| C-SHAPE-05 | The held line stays at least 3 m goal-side of a ball in the third | A, B |

The machine view is `data/match_shape_constraints.json`; the prose mirror is
`data/match_shape_constraints.md`. There is no tier C: each fact is a
single-tick inequality on the shape output, so an Alloy model would only
restate the oracle.

## Checker

```bash
python tools/check_match_shape_constraints.py --check --print-summary
python tools/check_match_shape_constraints.py --plants --print-summary
python tools/check_match_shape_constraints.py --oracle scripts/sim/match_engine/match_shape_constraints.gd
```

Tier A is `MatchShapeConstraints.audit(engine, "shape")`, dispatched from the
shape pass in open play and from a restart, behind the same test-only `enabled`
switch as `match_phase_constraints.gd`. Tier B is `tests/test_match_shape_fuzz.gd`
over random `line`, `press`, `press_trigger`, marking, formation and box state.

The domain cites `C-MARK-01` for the 26/30 m marking band; it never restates it.
