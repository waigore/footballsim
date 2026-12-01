module match_phase_restart_cause

sig Team {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

abstract sig Cause {}
one sig GoalCause, BallOut, Foul, PeriodStart extends Cause {}

sig Restart {
  cause: one Cause,
  kind: one RestartKind,
  team: one Team,
  entitled: one Team
}

// C-PHASE-04
assert C_PHASE_04 {
  all r: Restart |
    (r.cause = GoalCause implies r.kind = Kickoff) and
    (r.cause = BallOut implies r.kind in ThrowIn + Corner + GoalKick) and
    (r.cause = Foul implies r.kind in FreeKick + Penalty) and
    (r.cause = PeriodStart implies r.kind = Kickoff) and
    r.team = r.entitled
}

check C_PHASE_04 for 2 Restart, 2 Team
