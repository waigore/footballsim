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
| C-CONTACT-06 | A save rebound leaves at a handling-scaled share of incoming speed (0.25 down to 0.12) capped at 4.5 m/s, and untouched settles 3-12 m from the save spot. | A, B |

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

Across all three save paths — the goal-line save, a claim parry, and an
end-of-period penalty parry — the rebound speed scales with the incoming shot
speed times a handling-based share running from `0.25` (weak handler) down to
`0.12` (strong handler), with a small seeded draw (`±6%`, clamped inside
`0.12..0.25`) and a hard `4.5 m/s` cap. All three paths use the same softened
pop-up (`z = 0.25 m`, `vz = 0.55 m/s`) so an untouched rebound drops near the
keeper and settles `3-12 m` from the save spot. Direction and start point are
unchanged.

## Checker

```bash
python tools/constraints/check.py --domain match-contact --check --plants --print-summary
python tools/constraints/check.py --domain match-contact --oracle scripts/sim/match_engine/match_contact_constraints.gd
```

Tier A is `MatchContactConstraints.audit(scope, record)`, called from the
goal-line save, the claim parry, the period-penalty parry and the shot block.
Tier B is `tests/test_match_contact_constraints.gd`.
