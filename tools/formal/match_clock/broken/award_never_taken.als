module match_clock_award_never_taken

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Phase {}
one sig Play, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

sig Period {
  phase: one Phase
}

sig Penalty {
  period: one Period,
  awarded: one Bool,
  taken: one Bool,
  pending: one Bool
}

fact whistleBeatsAward {
  some p: Period, k: Penalty |
    k.period = p and k.awarded = Yes and k.taken = No and
    k.pending = No and p.phase = HalfT
}

// C-CLOCK-01
assert C_CLOCK_01 {
  all p: Period, k: Penalty |
    k.period = p and k.pending = Yes implies
      p.phase not in HalfT + ETBreak + ShootoutP + FullTime
  all k: Penalty | k.awarded = Yes implies
    (all p: Period | k.period = p and p.phase in HalfT + ETBreak + ShootoutP + FullTime
      implies k.taken = Yes)
}

check C_CLOCK_01 for 2 Period, 2 Penalty, 2 Bool
