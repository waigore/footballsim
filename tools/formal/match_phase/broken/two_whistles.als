module match_phase_two_whistles

sig Offside {
  whistles: one Int
}

// C-PHASE-11
assert C_PHASE_11 { all o: Offside | o.whistles = 1 }

check C_PHASE_11 for 2 Offside, 8 Int
