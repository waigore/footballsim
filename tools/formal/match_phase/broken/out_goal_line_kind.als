module match_phase_out_goal_line_kind

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

abstract sig OutLine {}
one sig TouchLine, GoalLine extends OutLine {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

// The kind may ignore the last touch, so a goal-line exit can be a corner for
// the side that touched it last or a goal kick for the side that did not.
sig BallExit {
  line: one OutLine,
  defender: one Team,
  lastTouch: lone Team,
  possession: lone Team,
  loose: one Bool,
  away: one Team,
  kind: one RestartKind,
  entitled: one Team
}

// C-PHASE-20
assert C_PHASE_20 {
  all x: BallExit |
    x.away != x.defender and x.entitled in x.defender + x.away and
    (x.line = GoalLine implies
      (x.kind in Corner + GoalKick and
       (x.kind = Corner iff x.lastTouch = x.defender) and
       (x.kind = Corner implies x.entitled != x.defender) and
       (x.kind = GoalKick implies x.entitled = x.defender))) and
    (x.line = TouchLine implies
      (x.kind = ThrowIn and
       ((some x.lastTouch) implies x.entitled != x.lastTouch) and
       ((no x.lastTouch and x.loose = No and some x.possession) implies
          x.entitled != x.possession) and
       ((no x.lastTouch and (x.loose = Yes or no x.possession)) implies
          x.entitled = x.away)))
}

check C_PHASE_20 for 1 BallExit, 2 Team
