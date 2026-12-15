# Match phase constraints

Machine view: `data/match_phase_constraints.json`; prose mirror:
`data/match_phase_constraints.md`.

A match moves through `play`, `restart`, `goal`, `half_time`, `et_break`,
`shootout` and `full_time`. Only the listed transitions exist. A goal returns to
a kickoff for the conceding side. The clock gates half-time, full-time, extra
time and the shootout. Each restart carries the kind and team its cause
requires. The score equals the goal events, and shootout kicks never touch it. A
sent-off player never returns. The offside sub-state models position,
involvement, deliberate play, restart exemption and one whistle per phase.

`C-PHASE-01..06` hold in all three tiers; `C-PHASE-07..13` in the model, the
engine oracle (`MatchPhaseOffside`, and the abandon checks) and the fuzz.
`C-PHASE-14` makes a ball between the posts and under the bar one goal, an own
goal only from a defending last fair touch (keeper included), never a corner,
with kick-off to the conceding side. A touch from an illegal contest, a held
ball or the protected window, is not fair and never transfers the last touch.
`C-PHASE-15` makes a penalty goal the taker's, never an own goal, and a held and
carried penalty own goal carries no penalty mark.
`C-PHASE-22` names a dead ball's taker, `C-PHASE-23` holds the corner and
free-kick 9.15 m ring every restart tick (with the free-kick goal-line
exception), `C-PHASE-24` fixes the indirect free kick and the corner's aim,
`C-PHASE-25` keeps one base wait per kind and `C-PHASE-26` scales the late-game
hold. `C-PHASE-34` holds every goal-kick opponent outside the area at the
18-yard line. `C-PHASE-27..36` are the keeper's Law 12 set: hands inside his
area, no teammate kick or throw-in, no re-handle, an eight-second corner, an AI
that avoids illegal claims, an unstrippable hold, short-kick gates, and a
two-second protected feet window inside his area
([DR-20261206-04](https://github.com/waigore/footballsim/wiki/dr-20261206-04),
[Open play](https://github.com/waigore/footballsim/wiki/open-play#goalkeeping)).
`C-PHASE-12` ends the match the tick a side drops below seven on the
pitch; `C-PHASE-13` writes 3–0 to the side still at seven, or keeps a live lead
already above 3–0, and never lets the short side keep a lead. A void, both sides
short, is 0–0 ([DR-20261201-11](https://github.com/waigore/footballsim/wiki/dr-20261201-11)).

The model spans the whole machine: a `Half` row (regulation's two, extra time's
two) that each gate names, a `Possession` row whose owner follows the event that
won or lost the ball, and one ordered event chain over goals, restarts, shootout
kicks and sending-offs. So a goal's next event is its conceding side's kickoff, a
restart hands possession to the side it is for, and a shootout kick sits in the
second half or extra time's second period.

## Checker

```bash
python tools/constraints/check.py --domain match_phase --check --print-summary
python tools/constraints/check.py --domain match_phase --plants --print-summary
python tools/constraints/check.py --domain match_phase --oracle scripts/sim/match_engine/match_phase_constraints.gd
python tools/constraints/check.py --domain match_phase --alloy tools/formal/match_phase/model.als
```

Tier A is `MatchPhaseConstraints.audit(scope, engine)`, dispatched from the
engine's commit points and enabled only in tests. Its `enabled` switch also arms
the offside sub-state and `MatchKeeperChecks`, which audit the mark, whistle,
claim, save, keeper hand offence and release. Tier B is
`tests/test_match_phase_constraints.gd`. Tier C is `tools/formal/match_phase/`.
The domain cites `C-MATCH-09` for the send-off log and moves the substitution
windows with `C-SUB-*`; it never restates them.

Do not carry IDs in `.gd` comments; the registry is the machine view.
