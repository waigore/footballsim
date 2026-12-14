# Match contact constraints

The save and block contact model's named invariants. This page is the prose
view; the machine view is `data/match_contact_constraints.json`, and this file
mirrors the wiki page of the same name, so both move in the same change. The
checker `python tools/constraints/check.py --domain match-contact --check
--print-summary` fails when an ID is on one side and not the other.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-CONTACT-01 | An unreachable goal-plane crossing is never saved and never mutates the ball. | A, B |
| C-CONTACT-02 | An unreachable shot intercept never makes block contact. | A, B |
| C-CONTACT-03 | On a save or block the rebound starts within stretch of the pre-contact stance. | A, B |
| C-CONTACT-04 | A save rebound starts within a small body offset of the goal-plane crossing, never a goal-mouth teleport. | A, B |
| C-CONTACT-05 | The priced save's zero-chance boundary is exactly the contact stretch. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |

There is no tier C model. The facts are real-valued distances and speed-scaled
reflections; Alloy's relational worlds do not carry them, so the seeded fuzz
owns the metric boundary instead of a model that would have to be numeric.

## The contact model

The keeper's stretch is `min(2.4, dive_reach + 1.05)`; an outfielder's stretch
is `min(1.15, 0.80 + phy × 0.007)`. Both are horizontal 2D distances. A contact
is the reachable point toward the ball, capped at stretch. The body snaps to
that point at the contact tick, the ball starts there, and the rebound reflects
the incoming velocity about the body-to-ball direction. Outside stretch there
is no save and no block contact.

The goal-plane crossing uses the crossing point itself, minus a small play-on
inset, so the rebound never starts from a goal-mouth teleport. The priced save
uses the same stretch: `line_save_chance` returns zero at or beyond stretch, so
the zero-chance boundary is the contact boundary.

## Checker

```bash
python tools/constraints/check.py --domain match-contact --check --plants --print-summary
python tools/constraints/check.py --domain match-contact --oracle scripts/sim/match_engine/match_contact_constraints.gd
```

Tier A is `MatchContactConstraints.audit(scope, record)`, called from the
goal-line save, the period-penalty parry and the shot block. Tier B is
`tests/test_match_contact_constraints.gd`.
