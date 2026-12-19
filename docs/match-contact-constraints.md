# Match contact constraints

Save and block contact is a sim invariant: a rebound must start from a body
that stretched toward the ball, and an unreachable ball must never invent
contact. The machine view is `data/match_contact_constraints.json`; the prose
mirror is `data/match_contact_constraints.md`. This page is the short domain
guide.

The keeper's stretch is `min(2.4, dive_reach + 1.05)`; an outfielder's stretch
is `min(1.15, 0.80 + phy × 0.007)`. Both are horizontal 2D distances. A contact
is the reachable point toward the ball, capped at stretch. The body snaps to
that point at the contact tick, the ball starts there, and the rebound reflects
the incoming velocity about the body-to-ball direction. Outside stretch there
is no save and no block contact.

`C-CONTACT-01` says an unreachable goal-plane crossing is never saved and never
mutates the ball. `C-CONTACT-02` says the same for a shot intercept. `C-CONTACT-03`
puts every save or block rebound within stretch of the pre-contact stance.
`C-CONTACT-04` keeps a save rebound at the goal-plane crossing, minus the small
play-on inset, never a goal-mouth teleport. `C-CONTACT-05` makes the priced
save's zero-chance boundary the contact stretch, so pricing and contact agree.
`C-CONTACT-06` scales every save rebound speed (goal-line save, claim parry,
period-penalty parry) to a handling-based share of incoming speed (`0.25` weak
to `0.12` strong, ±6% draw), capped at `4.5 m/s` with a soft pop-up
(`z = 0.25 m`, `vz = 0.55 m/s`), so untouched rebounds settle `3–12 m` from the
save spot.

The keeper claim and hold keep their own **1.75 m / 1.2 m** radii; the stretch
rules govern line saves and shot blocks only. Height gates are unchanged: a
block is under **1.9 m**, a claim under **2.6 m**, and a goal-plane crossing is
under the bar. The period-penalty parry uses the same placement; its completion
and no-rebound-goal laws are unchanged. The own-goal keep-out bias stays.

The facts are real-valued distances and speed-scaled reflections. Alloy's
relational worlds do not carry them, so the domain uses tier A (runtime oracle)
and tier B (seeded property fuzz) only; there is no tier C model.

## Checker

```bash
python tools/constraints/check.py --domain match-contact --check --print-summary
python tools/constraints/check.py --domain match-contact --plants --print-summary
python tools/constraints/check.py --domain match-contact --oracle scripts/sim/match_engine/match_contact_constraints.gd
```

Tier A is `MatchContactConstraints.audit(scope, record)`, called from the
goal-line save, the claim parry, the period-penalty parry and the shot block.
Tier B is `tests/test_match_contact_constraints.gd`.

Do not carry IDs in `.gd` comments; the registry is the machine view.
