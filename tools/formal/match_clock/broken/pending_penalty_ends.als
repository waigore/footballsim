module match_clock_pending_ends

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

fact endsOnPending {
  some p: Period |
    p.phase = FullTime and
    (some k: Penalty | k.period = p and k.pending = Yes and k.awarded = Yes)
}

// C-CLOCK-01
assert C_CLOCK_01 {
  all p: Period, k: Penalty |
    k.period = p and k.pending = Yes implies
      p.phase not in HalfT + ETBreak + ShootoutP + FullTime
}

check C_CLOCK_01 for 2 Period, 2 Penalty, 2 Bool
