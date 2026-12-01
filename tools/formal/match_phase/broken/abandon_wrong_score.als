module match_phase_abandon_wrong_score

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Outcome {
  abandoned: one Bool,
  shortOnly: one Bool,
  liveFor: one Int,
  liveAgainst: one Int,
  finalFor: one Int,
  finalAgainst: one Int
}

// C-PHASE-13
assert C_PHASE_13 {
  all x: Outcome | x.abandoned = Yes implies
    ((x.shortOnly = No) implies
      (x.finalFor = 0 and x.finalAgainst = 0)) and
    ((x.shortOnly = Yes) implies
      ((x.liveFor - x.liveAgainst > 3) implies
        (x.finalFor = x.liveFor and x.finalAgainst = x.liveAgainst)) and
      ((x.liveFor - x.liveAgainst <= 3) implies
        (x.finalFor = 3 and x.finalAgainst = 0)))
}

check C_PHASE_13 for 1 Outcome, 4 Int
