module stamina_bounds_below_floor

open util/ordering[Condition]

sig Condition {}

// Two atoms up from empty, about a quarter of a full body.
fun floor: Condition { first.next.next }

abstract sig Phase {}
one sig Play extends Phase {}
one sig HalfTime extends Phase {}

sig Tick {
  beforeTick: one Condition,
  afterTick: one Condition,
  phase: one Phase
}

// Broken: no fact holds the tick on the floor, so play may run a body below it.
fact play_can_fall {
  some t: Tick | t.phase = Play and lt[t.afterTick, floor]
}

// C-STAM-01
assert C_STAM_01 {
  all t: Tick | gte[t.afterTick, floor]
}

check C_STAM_01 for 3 Tick, 8 Condition
