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
| C-CONTACT-07 | On every won tackle that strips a carrier, the beaten carrier's recovery lockout (at least 0.95 s) strictly exceeds the tackler's (0.0 s clean or 0.28 s knock loose); the carrier makes no touch, claim or tackle inside that window; and a knock-loose starts on the tackler's side and leaves away from the carrier at 4.5 to 7.0 m/s with own-goal keep-out bias in the defending box. | A, B |
| C-CONTACT-08 | No active two-player duel between the same opposing pair (at least 2 opposing transfers) exceeds 3.5 s of match time; once it reaches 3.0 s the backstop resolves it. | A, B |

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

The tackle model splits a win by the defender's rating: a clean win when the
tackle roll lands inside `clamp(0.35 + def × 0.40, 0.35, 0.75)` of the chance
(0.0 s tackler lockout, 0.25 s action time, immediate claim) and a knock-loose
otherwise (0.28 s tackler lockout, ball 0.45 m toward the knock direction at
4.5–7.0 m/s on the ground, away from the carrier and out of the defender's
own goal). The beaten carrier is always locked out for 0.95 s; a missed
tackle locks the defender out for 0.75 s. The two-player duel tracker carries
the active pair, start clock, opposing transfer count and the last touch
clock. A third-player touch, out of play, restart, goal, half-time, clean
separation above 3.5 m or a held ball with no opposing touch for 1.2 s resets
it. At 3.0 s with at least two opposing transfers the backstop awards a foul
against the challenger (30%) or clears the ball firmly away (70%, 100% if
loose), locking both out for 0.85 s. No active exchange exceeds 3.5 s.
Backstop events never count as tackles or dispossessions.

## Checker

```bash
python tools/constraints/check.py --domain match-contact --check --plants --print-summary
python tools/constraints/check.py --domain match-contact --oracle scripts/sim/match_engine/match_contact_constraints.gd
```

Tier A is `MatchContactConstraints.audit(scope, record)`, called from the
goal-line save, the claim parry, the period-penalty parry, the shot block, the
tackle win and the duel reset/backstop. Tier B is
`tests/test_match_contact_constraints.gd` and the full-match survey
`tools/sim/duel_survey.gd`.
