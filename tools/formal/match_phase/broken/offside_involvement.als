module match_phase_offside_involvement

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Offside {
  position: one Bool,
  involved: one Bool,
  offence: one Bool
}

// C-PHASE-08
assert C_PHASE_08 {
  all o: Offside | o.offence = Yes implies (o.position = Yes and o.involved = Yes)
}

check C_PHASE_08 for 2 Offside
