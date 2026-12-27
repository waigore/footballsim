# Match phase constraints

The match phase machine's named invariants: which phases follow which, how a
goal returns to a kickoff, how restarts, the clock gates and the shootout move
the match, and the offside sub-state. This page is the prose view; the machine
view is `data/match_phase_constraints.json`, and this file mirrors the wiki
page of the same name, so both move in the same change. The checker
`python tools/constraints/check.py --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A, B or C.

The phase machine is spread across the clock, the decider, the restarts, the
rules and the shootout; the base clock stubs extra time and the shootout and the
leaf scripts override them. This domain proves the leaf behaviour. It does not
own the send-off log (`C-MATCH-*`) or the substitution windows (`C-SUB-*`); it
cites them.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PHASE-01 | Every phase transition is legal and only the listed transitions exist. | A, B, C |
| C-PHASE-02 | A goal scores once and returns to a kickoff for the conceding side. | A, B, C |
| C-PHASE-03 | Half-time, full-time, extra time and shootout gates follow the clock and the tie state. | A, B, C |
| C-PHASE-04 | Each restart has the correct kind and team for the event that caused it. | A, B, C |
| C-PHASE-05 | The score equals the goal events; shootout kicks never change the score. | A, B, C |
| C-PHASE-06 | A sent-off player never returns. | A, B, C |
| C-PHASE-07 | Offside position at a teammate's kick: in the opponents' half and nearer the goal line than the ball and the second-last opponent. | A, B, C |
| C-PHASE-08 | Offside position alone is not an offence: only defined involvement is. | A, B, C |
| C-PHASE-09 | Deliberate play resets the offside phase; a deflection or a save does not. | A, B, C |
| C-PHASE-10 | A direct goal kick, throw-in or corner does not create an offside offence. | A, B, C |
| C-PHASE-11 | One whistle per phase: one player count, one team count, one restart, flags cleared. | A, B, C |
| C-PHASE-12 | When either side's on-pitch count drops below seven the match ends abandoned on that tick; no further play, extra time or shootout. | A, B, C |
| C-PHASE-13 | An abandoned result is 3-0 to the side still at or above seven, or the live score when its lead over the side at fault is already above 3-0; the short side never keeps a lead. | A, B, C |
| C-PHASE-14 | A ball between the posts and under the bar is exactly one goal; it is an own goal exactly when the last fair touch is a defending player, keeper included; a touch from an illegal contest (a held ball or the protected distribution window) is not fair and never transfers the last touch for goal crediting; the scoring side is the side attacking that goal; it is never a corner and never returned to play; the phase after the goal leads to a kick-off for the conceding side. | A, B, C |
| C-PHASE-15 | A goal marked penalty is the taker's, never an own goal, and only the scoring side's score rises; a penalty the keeper holds and carries into his own net is an own goal with no penalty mark; the helper, when present, is a different player on the scoring side inside the 16-second window. | A, B, C |
| C-PHASE-16 | After a throw-in is awarded, and on every restart tick until the throw after movement, every opponent stands at least 2 m from the spot; the stand-off only moves opponents out, never in. | A, B, C |
| C-PHASE-17 | The ball is out the instant its point crosses a touchline or goal line; no touch or claim follows, and a goal-line crossing inside the goal mouth plus the 0.17 m frame band is resolved as goal, save, woodwork or goal-line out before any out-of-play lock, with no player or keeper interaction behind the line. | A, B |
| C-PHASE-18 | An out ball coasts into the run-off and ends the coast at 3.0 m past the crossed line or when its horizontal speed is at or below 0.05 m/s, whichever comes first. | A, B |
| C-PHASE-19 | The restart snap waits for the coast to end; it never begins while the ball is still coasting. | A, B |
| C-PHASE-20 | A goal-line exit is a corner exactly when the last touch is the side defending that goal, and a goal kick otherwise (including no touch); a touchline exit is a throw-in to the side that did not touch it last, else to the side without the ball, else the away side; never both and never a home default. | A, B, C |
| C-PHASE-21 | The restart is put down on the line the ball crossed: a corner on that goal line at the flag on the half of the width the ball left, a goal kick 5.5 m in from that goal line at mid-width, and a throw-in on that touchline at the crossing length kept between 0.5 m and 104.5 m. | A, B, C |
| C-PHASE-22 | A throw-in, corner or free kick is taken by the nearest on-pitch outfield teammate to the spot, the lower shirt number breaking a tie, and never the keeper; a goal kick is taken by the keeper and a penalty by the best outfield penalty taker. | A, B, C |
| C-PHASE-23 | After a corner or free kick is awarded, and on every restart tick until the kick after movement, every opponent stands at least 9.15 m from the spot; the only nearer place is the free-kick goal line between the posts, and an opponent already outside the ring is never pulled in. | A, B, C |
| C-PHASE-24 | An indirect free kick is never a shot by the taker, a near-post corner is aimed toward the flag it was taken from, a far-post corner toward the other flag, and a penalty is taken from the mark. | A, B, C |
| C-PHASE-25 | Each restart kind has one base wait - kick-off 1.6 s, throw-in 1.5 s, goal kick 2.4 s, corner 3.2 s, free kick 2.8 s, penalty 3.6 s - and no caller or cause shortens it. | A, B, C |
| C-PHASE-26 | A restart hold is scaled by kind (throw-in 0.35, goal kick 0.7, corner 1.2, free kick 1.0) and, from the 70th minute, a lead lengthens it with time-wasting (1.6 + 0.9 x) while a deficit halves it (0.5); a leading side with time-wasting above 0.25 ignores the early exits until wait reaches patience times time-wasting, so the deliberate floor stays within patience, the 4.5 s cap and the time left in the period; kick-off and penalty never hold. | A, B |
| C-PHASE-27 | A keeper's legal hold or parry is only inside his own penalty area; a keeper handling outside his area is an ordinary handball, a direct free kick at the point of contact and never a save. | A, B, C |
| C-PHASE-28 | Inside his area a keeper may not handle a ball deliberately kicked by a teammate or received directly from a teammate's throw-in; the offence is an indirect free kick at the point of the handle, never a save. | A, B, C |
| C-PHASE-29 | After a keeper has released the ball he may not handle it again before another player touches it; the offence is an indirect free kick at the point of the handle, never a save. | A, B, C |
| C-PHASE-30 | A keeper may not control the ball with his hands for more than eight seconds; past eight seconds the match stops for a corner to the other side from the flag nearer where he stood. | A, B, C |
| C-PHASE-31 | The keeper's own decision path never elects a hand claim the law forbids in ordinary play: outside his area he plays with his feet, and on a teammate's kick or throw-in he controls with his feet. | A, B |
| C-PHASE-32 | While a keeper is legally holding the ball no opponent may take it off him; the hold is never stripped and the normal release stays at the short hold. | A, B, C |
| C-PHASE-33 | A keeper kicks short from his hands only when the side's possession is above 0.58, the pressure on him is under 0.9, a 62-in-100 roll passes and a teammate is within 34 m; otherwise he punts. | A, B |
| C-PHASE-34 | After a goal kick is awarded, and on every restart tick until the kick after movement, every opponent stands outside the kicking side's penalty area; the award moves anyone inside straight out to the 18-yard line at his own width, a target inside is clamped there, and an opponent already outside is never pulled in. | A, B, C |
| C-PHASE-35 | During a throw-in, goal kick, corner or free kick hold, every non-taker teammate of the restart side stands at least 3.0 m from the restart spot on every restart tick after movement; the award pushes anyone inside 3.35 m out to 3.35 m, a target inside is clamped to the floor, a teammate already outside is never pulled in, and the taker and assigned corner runners are exempt. | A, B, C |
| C-PHASE-36 | A keeper's feet possession inside his own penalty area is never stripped during the two-second distribution window that opens when he gains the ball there (a goal kick kept or received, a back-pass control, a parry played with the feet, or a catch put down) and ends when he releases it or the window expires, whichever comes first; after the window he is an ordinary carrier and normal tackles apply. | A, B, C |
| C-PHASE-37 | During the goal phase, from the scoring tick through every tick until the kick-off, the ball stays on the turf (z = 0) inside the conceding goal's net (0 to GOAL_D = 2.1 m past that goal line and within GOAL_W = 7.32 m across mid-width, inset 0.35 m from the back and side netting), rebounding with damping off the back and side netting and never exiting back onto the pitch. | A, B |
| C-PHASE-38 | Every goal-line exit in any half or extra-time period locks to the goal line the ball actually crossed, which is the defending side's own goal line; the locked side and crossing x match that line, the ball never snaps to the opposite end, and any corner or goal kick is placed at that same end. | A, B, C |
| C-PHASE-39 | On the goal line, a crossing inside the goal mouth and under the bar is allowed only for a branch that is neither miss nor frame; planned goals and miss branches leave without consulting the frame; otherwise a post or bar inside the 0.17 m frame band with the attacking side last touch is credited as woodwork, clears the shot state and rebounds 0.55 m back into play with inward horizontal velocity, while a defending last touch falls through to a goal-line exit; neither frame nor miss ever scores as goal mouth and a planned goal is never denied by the frame. | A, B, C |
| C-PHASE-40 | Every out-of-play restart (goal kick, corner, throw-in) runs one deterministic 1.00 s ball placement transition on match time with zero random draws: 0.00-0.25 s fade-out at the coast end point from opacity 1 to 0, 0.25-0.75 s hidden, 0.75-1.00 s fade-in at the restart spot from opacity 0 to 1; the ball is never marked or shown on the restart spot before 0.75 s, placement completes by 1.00 s strictly before the restart is executed, and non-out-of-play restarts (kick-off, free kick, penalty) are immediately placed at opacity 1. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/match_phase/` | CI tier 2, never the merge gate |

The model carries the whole machine, not just the predicates: a `Half` row
(regulation's first and second, then extra time's first and second) that every
gate names, a `Possession` row whose owner follows the event that won or lost
the ball, and one ordered event chain over goals, restarts, shootout kicks and
sending-offs so "the event after a goal" has exactly one answer. A goal's next
event is its conceding side's kickoff; a restart's possession goes to the side
the restart is for; a shootout kick lands in the second half or the second
period of extra time.

## The ball out of play

`C-PHASE-17` to `C-PHASE-21` cover the out. The point crossing a line is the
whole test: no touch or claim follows, height does not keep the ball in, and the
engine interpolates the crossing point on the goal line before any player or
keeper interaction runs. The early out-of-play lock only takes wide crossings
outside the goal mouth plus the `0.17 m` frame band (`|cross_y - W/2| > GOAL_W/2
+ 0.17 m`); every crossing inside that band passes to the goal-line verdict. A
point past a goal line beats a touchline even at a corner flag. `C-PHASE-18`
bounds the coast at 3.0 m past the crossed line, or a near stop at 0.05 m/s;
`C-PHASE-19` keeps the restart snap behind that coast. `C-PHASE-20` locks the
kind and side from the crossed line and the last touch, and `C-PHASE-21` puts
the restart on the line it crossed.

`C-PHASE-38` locks every goal-line exit to the line the ball actually crossed,
which is the defending side's own goal line in every half and extra-time period,
so the ball never snaps to the opposite end and the resulting corner or goal
kick sits at that crossed end. `C-PHASE-39` fixes the four shot branches
(`planned`, `save`, `frame`, `miss`, with deflections and loose balls empty): a
crossing inside the goal mouth and under the bar is allowed only when the branch
is neither `miss` nor `frame`; a planned goal and a wide miss leave without
consulting the frame; otherwise a post or bar inside the `0.17 m` band with the
attacking side last touch is credited as woodwork, clears the shot state and
rebounds `0.55 m` back into play with inward horizontal velocity (`0.45` of the
incoming x-speed off the bar, `0.55` plus lateral roll off a post), while a
defending last touch falls through to a goal-line exit. The `frame` branch is
aimed at the bar `0.05 m` over its height or `0.07 m` outside a post, and its
flight time uses the distance to the actual aim point.

`C-PHASE-40` runs the deterministic 1.00 s ball placement transition for every
out-of-play restart inside the existing base wait: 0.25 s fade-out at the coast
end point, a 0.50 s hidden retrieval gap, then a 0.25 s fade-in on the restart
spot, with zero random draws; non-out-of-play restarts stay immediately placed.

## The goal credit

`C-PHASE-14` says the last fair touch decides: a ball between the posts and
under the bar is exactly one goal for the side attacking that goal, and an own
goal exactly when the last fair touch is a defending player, the keeper
included. A touch from an illegal contest — a held ball or the protected
distribution window — is not a fair touch and never transfers the last touch,
so a loot-and-deflect goal credits the attacking side. There is no third
outcome — never a corner, never returned to play — and the phase after a goal is
the conceding side's kick-off. The goal audit snapshot carries the last-touch
team, the keeper flag, the own-goal flag, the scorer's team, the helper's team
and time.

`C-PHASE-36` protects the keeper's feet possession inside his own penalty area
for two seconds after he gains the ball there, or until he releases it. He may
be closed down, but the tackle gate is off against him; after the window he is
an ordinary carrier. `C-PHASE-32` keeps its hold protection unchanged, and
`C-PHASE-34` keeps the goal-kick box hold only until the kick is taken.

`C-PHASE-15` makes a penalty goal the taker's, never an own goal, with no
helper. A penalty a keeper holds and carries over his own line is an own goal
with no penalty mark, and any helper is a different player on the scoring side
inside the sixteen-second window ([DR-20261203-13](https://github.com/waigore/footballsim/wiki/dr-20261203-13)).

`C-PHASE-37` keeps the ball in the conceding goal's net for the whole goal
phase: the net is 2.1 m deep and 7.32 m wide, with the collision planes inset
0.35 m from the back and side netting; on the scoring tick the ball sits on the
turf, keeps 20% of its incoming horizontal speed, and is resolved against those
bounds; on each goal-phase tick it rolls at 55% speed, rebounds off the back or
side netting at 0.25 normal restitution with 0.45 tangential damping, and never
crosses back onto the pitch (the mouth clamps at the goal line).

## The silent drift this domain fixes

A restart for the wrong team, a goal without its kickoff, or a shootout that
moves the match score reads as a normal result. The same kickoff is reached from
a goal, half-time and the extra-time break, so an example test samples only a
few orders. The oracle checks the engine at each natural commit; the fuzz samples
sequences; the model proves the design over every event order.

Offside is enforced by the watched engine: `_mark_offside_at_kick` records the
phase team and flags the teammates who are in an offside position at a
teammate's kick, the per-tick involvement checks whistle only for a challenge,
an obstructed sight line or a blocked run, a defender's claim resets the phase
while a block, parry or woodwork keeps it, and a direct goal kick, throw-in or
corner is exempt. The referee names the player, counts the player and team once
and awards an indirect free kick. The auto path is a scoreline model with no
phases, so it carries no offside call.

## Where the rules live

- The laws: the wiki Simulation rules.
- The send-off log: `match-report`.
- The substitution windows: `substitutions`.

## For agents

- Registry: `data/match_phase_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/check.py --check`,
  `--plants`, `--alloy tools/formal/match_phase/model.als`, `--oracle
  scripts/sim/match_engine/match_phase_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
