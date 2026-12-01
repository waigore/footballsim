module match_phase_half_gate

abstract sig Phase {}
one sig Play, RestartP, GoalP, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

enum HalfIndex { First, Second, FirstET, SecondET }

sig Half { index: one HalfIndex }

sig Gate {
  to: one Phase,
  closes: lone Half
}

// C-PHASE-03
assert C_PHASE_03 {
  all g: Gate |
    (g.to = HalfT implies (some g.closes and g.closes.index = First)) and
    (g.to = ETBreak implies (some g.closes and g.closes.index in Second + FirstET)) and
    (g.to = ShootoutP implies (some g.closes and g.closes.index in Second + SecondET))
}

check C_PHASE_03 for 2 Gate, 2 Half
