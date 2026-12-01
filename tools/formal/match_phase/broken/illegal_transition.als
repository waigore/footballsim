module match_phase_illegal_transition

abstract sig Phase {}
one sig Play, RestartP, GoalP, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

sig Transition {
  from: one Phase,
  to: one Phase
}

// C-PHASE-01
assert C_PHASE_01 {
  all t: Transition |
    (t.from = Play implies
      t.to in RestartP + GoalP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = RestartP implies
      t.to in Play + RestartP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = GoalP implies t.to = RestartP) and
    (t.from = HalfT implies t.to = RestartP) and
    (t.from = ETBreak implies t.to = RestartP) and
    (t.from = ShootoutP implies t.to = FullTime)
}

check C_PHASE_01 for 2 Transition
