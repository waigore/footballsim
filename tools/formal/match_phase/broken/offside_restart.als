module match_phase_offside_restart

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

sig Offside {
  restartKind: one RestartKind,
  offence: one Bool
}

// C-PHASE-10
assert C_PHASE_10 {
  all o: Offside |
    (o.restartKind = GoalKick or o.restartKind = ThrowIn or o.restartKind = Corner)
    implies o.offence = No
}

check C_PHASE_10 for 2 Offside
