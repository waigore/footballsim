module stamina_monotone_rises_in_play

open util/ordering[Condition]

sig Condition {}

abstract sig Phase {}
one sig Play extends Phase {}
one sig HalfTime extends Phase {}

sig Tick {
  before: one Condition,
  after: one Condition,
  phase: one Phase
}

// Broken: a play tick may raise the reading.
fact play_can_rise {
  some t: Tick | t.phase = Play and gt[t.after, t.before]
}

// C-STAM-03
assert C_STAM_03 {
  all t: Tick | t.phase = Play implies lte[t.after, t.before]
}

check C_STAM_03 for 3 Tick, 8 Condition
