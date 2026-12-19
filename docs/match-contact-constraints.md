# Match contact constraints

Save, block, tackle-release and duel-cap invariants. The machine view is
`data/match_contact_constraints.json`; the prose mirror is
`data/match_contact_constraints.md`. The short domain guide.

The keeper's stretch is `min(2.4, dive_reach + 1.05)`; an outfielder's is
`min(1.15, 0.80 + phy × 0.007)`. A contact is the reachable point toward the
ball, capped at stretch. The body snaps there, the ball starts there, and the
rebound reflects the incoming velocity about the body-to-ball direction.
Outside stretch there is no save or block contact.

`C-CONTACT-01` says an unreachable goal-plane crossing is never saved and never
mutates the ball; `C-CONTACT-02` says the same for a shot intercept.
`C-CONTACT-03` keeps save and block rebounds within stretch of the pre-contact
stance. `C-CONTACT-04` keeps a save rebound at the goal-plane crossing minus the
play-on inset, never a goal-mouth teleport. `C-CONTACT-05` makes the priced
save's zero-chance boundary the contact stretch. `C-CONTACT-06` scales every
save rebound speed (goal-line save, claim parry, period-penalty parry) to a
handling share of incoming speed (`0.25` weak to `0.12` strong, ±6% draw),
capped at `4.5 m/s` with a softened pop-up (`z = 0.25 m`, `vz = 0.55 m/s`), so
untouched rebounds settle `3–12 m` from the save spot.

`C-CONTACT-07` covers a won tackle. The beaten carrier is locked out for
`0.95 s`; a missed tackle locks the defender out for `0.75 s`. A clean win
(roll inside `clamp(0.35 + def × 0.40, 0.35, 0.75)` of chance) claims with a
`0.0 s` tackler lockout and `0.25 s` action time; any other win is a knock-loose
with a `0.28 s` tackler lockout, the ball `0.45 m` from the tackler on the
ground at `4.5–7.0 m/s` away from the carrier and away from the defender's own
goal inside the box. The carrier makes no touch, claim or tackle inside their
window.

`C-CONTACT-08` covers the two-player duel tracker: the active pair, start clock
and opposing transfer count ride snapshots and reset on a third-player touch,
out of play, restart, goal, half-time or clean separation above `3.5 m` while
one holds the ball. At `3.0 s` with at least two opposing transfers the
backstop fouls the challenger (`30%`) or clears the ball away (`70%`, `100%`
if loose) and locks both out for `0.85 s`. No active exchange exceeds `3.5 s`;
backstop events never count as tackles or dispossessions.

The keeper claim and hold keep their **1.75 m / 1.2 m** radii; the stretch
rules govern line saves and shot blocks only. Height gates are unchanged: a
block is under **1.9 m**, a claim under **2.6 m**, and a goal-plane crossing is
under the bar. Period-penalty placement and no-rebound-goal laws are unchanged.
The facts are real-valued, so the domain uses tier A (runtime oracle) and tier B
(seeded property fuzz) only; there is no tier C model.

## Checker

```bash
python tools/constraints/check.py --domain match-contact --check --plants --print-summary
python tools/constraints/check.py --domain match-contact --oracle scripts/sim/match_engine/match_contact_constraints.gd
```

Tier A is `MatchContactConstraints.audit(scope, record)`, called from the
goal-line save, claim parry, period-penalty parry, shot block, tackle win and
duel reset/backstop. Tier B is `tests/test_match_contact_constraints.gd` and
`tools/sim/duel_survey.gd`.

Do not carry IDs in `.gd` comments; the registry is the machine view.
