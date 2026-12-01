module match_phase_open_gate

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Phase {}
one sig Play, RestartP, GoalP, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

sig Gate {
  from: one Phase,
  to: one Phase,
  level: one Bool,
  allowed: one Bool,
  requiresWinner: one Bool
}

// C-PHASE-03
assert C_PHASE_03 {
  all g: Gate |
    (g.to = ETBreak implies
      (g.level = Yes and g.allowed = Yes and g.requiresWinner = Yes)) and
    (g.to = ShootoutP implies (g.level = Yes and g.requiresWinner = Yes)) and
    (g.to = HalfT implies g.from = Play)
}

check C_PHASE_03 for 2 Gate
