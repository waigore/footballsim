module match_phase_out_spot_line

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

abstract sig OutLine {}
one sig TouchLine, GoalLine extends OutLine {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

// The spot may sit on a different line from the one the ball crossed.
sig BallExit {
  line: one OutLine,
  kind: one RestartKind,
  spotLine: one OutLine,
  spotOnCrossedLine: one Bool,
  flagHalf: one Bool,
  spotAlong: one Bool,
  spotInsetM: one Int
}

// C-PHASE-21
assert C_PHASE_21 {
  all x: BallExit |
    x.spotLine = x.line and x.spotOnCrossedLine = Yes and
    (x.kind = Corner implies x.flagHalf = Yes) and
    (x.kind = ThrowIn implies x.spotAlong = Yes) and
    (x.kind = GoalKick implies x.spotInsetM >= 5)
}

check C_PHASE_21 for 1 BallExit, 2 Team, 5 Int
