module match_phase_short_side_plays_on

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Outcome {
  onPitch: one Int,
  abandoned: one Bool
}

// C-PHASE-12
assert C_PHASE_12 { all x: Outcome | x.onPitch < 7 implies x.abandoned = Yes }

check C_PHASE_12 for 1 Outcome, 8 Int
