module stamina_monotone_rises_in_play

open util/ordering[Condition]

sig Condition {}

abstract sig Phase {}
one sig Play extends Phase {}
one sig HalfTime extends Phase {}

sig Tick {
  beforeTick: one Condition,
  afterTick: one Condition,
  phase: one Phase
}

// Broken: a play tick may raise the reading.
fact play_can_rise {
  some t: Tick | t.phase = Play and gt[t.afterTick, t.beforeTick]
}

// C-STAM-03
assert C_STAM_03 {
  all t: Tick | t.phase = Play implies lte[t.afterTick, t.beforeTick]
}

check C_STAM_03 for 3 Tick, 8 Condition
