module match_phase_nearest_outfielder_took_the_corner

abstract sig Bool {}
one sig Yes, No extends Bool {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

sig RestartSetup {
  kind: one RestartKind,
  takerOutfield: one Bool,
  takerKeeper: one Bool,
  nearestOutfield: one Bool,
  shirtLowest: one Bool
}

// The keeper is allowed to take a corner here.
fact brokenTaker {
  some r: RestartSetup |
    r.kind = Corner and r.takerKeeper = Yes and r.nearestOutfield = No
}

// C-PHASE-22
assert C_PHASE_22 {
  all r: RestartSetup |
    r.kind in ThrowIn + Corner + FreeKick implies
      (r.takerOutfield = Yes and r.takerKeeper = No and
       r.nearestOutfield = Yes and r.shirtLowest = Yes)
}

check C_PHASE_22 for 2 RestartSetup, 3 RestartKind, 2 Bool
