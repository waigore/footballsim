# Live-attrs constraints

The watched match reads the full sub-stat sheet through locked blends, while
Poisson and the Simplified cards keep the stored face bars. The machine view is
`data/live_attrs_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-ATTR-01 | A watched player's face bar is the locked blend of his sub-stat sheet, and a player with no sheet falls back to the stored face bar. | A, B |
| C-ATTR-02 | Every live face bar stays inside the min..max envelope of the sub-stats it blends and inside the 1-99 card range. | A, B |
| C-ATTR-03 | The team-centred specialist multiplier inside expected_goals lies in 0.88..1.12 and prices a team-average shooter at par. | A, B |
| C-ATTR-04 | The AI shot gate splits at 16 m: under 16 m reads the finishing blend, 16 m and over reads the long-shot blend. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |

Each fact is a single-pass structural check on one blend or one factor, so an
Alloy model would only restate the oracle; the domain carries A and B only.

## Checker

```bash
python tools/constraints/check_live_attrs_constraints.py --check --print-summary
python tools/constraints/check_live_attrs_constraints.py --plants --print-summary
python tools/constraints/check_live_attrs_constraints.py --oracle scripts/sim/match_engine/attr_live_constraints.gd
```

Tier A is `AttrLiveConstraints.audit(scope, record)`, dispatched beside the
squad build and the shot, behind the same test-only `enabled` switch as
`match_shape_constraints.gd`, never aborting a release match.

## For agents

- Registry: `data/live_attrs_constraints.json`; mirror: this page.
- Blends: `scripts/sim/attrs/live_attrs.gd`. Shooter check: `expected_goals`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
