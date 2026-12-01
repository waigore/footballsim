module match_phase_offside_reset

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Offside {
  position: one Bool,
  offence: one Bool,
  deliberatePlay: one Bool,
  deflected: one Bool,
  saved: one Bool
}

// C-PHASE-09
assert C_PHASE_09 {
  all o: Offside |
    (o.deliberatePlay = Yes implies o.offence = No) and
    ((o.deflected = Yes or o.saved = Yes) implies o.position = Yes)
}

check C_PHASE_09 for 2 Offside
