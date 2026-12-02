module match_clock_extension_board

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Period {
  limit: one Int,
  clock: one Int,
  added: one Int,
  awardAdded: one Int,
  extended: one Bool
}

fact boardMoved {
  some p: Period | p.extended = Yes and p.added != p.awardAdded
}

// C-CLOCK-02
assert C_CLOCK_02 {
  all p: Period | p.extended = Yes implies (p.clock >= p.limit and p.added = p.awardAdded)
}

check C_CLOCK_02 for 2 Period, 8 Int, 2 Bool
