module match_phase_ring_opponent_inside_the_corner

abstract sig Bool {}
one sig Yes, No extends Bool {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

sig RestartSetup {
  kind: one RestartKind,
  insideOpponents: one Int,
  goalLineExempt: one Int,
  pulledIn: one Bool
}

// A corner lets an opponent stand inside the ring.
fact brokenRing {
  some r: RestartSetup | r.kind = Corner and r.insideOpponents = 1
}

// C-PHASE-23
assert C_PHASE_23 {
  all r: RestartSetup |
    r.pulledIn = No and r.insideOpponents >= 0 and
    (r.kind = Corner implies (r.insideOpponents = 0 and r.goalLineExempt = 0)) and
    (r.kind = FreeKick implies r.insideOpponents <= r.goalLineExempt)
}

check C_PHASE_23 for 2 RestartSetup, 3 RestartKind, 2 Bool, 4 Int
