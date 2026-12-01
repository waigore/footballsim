module match_phase_offside_position

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Offside {
  inOppHalf: one Bool,
  nearerThanBall: one Bool,
  nearerThanSecondLast: one Bool,
  position: one Bool
}

// C-PHASE-07
assert C_PHASE_07 {
  all o: Offside |
    o.position = Yes implies
      (o.inOppHalf = Yes and o.nearerThanBall = Yes and o.nearerThanSecondLast = Yes)
}

check C_PHASE_07 for 2 Offside
