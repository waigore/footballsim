module handball_penalty_off_mark

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Handling {
  keeper: one Bool,
  inBox: one Bool,
  penalty: one Bool,
  onMark: one Bool
}

// C-HANDBALL-01
assert C_HANDBALL_01 {
  all h: Handling |
    (h.inBox = Yes and h.keeper = No) implies (h.penalty = Yes and h.onMark = Yes)
}

check C_HANDBALL_01 for 3 Handling
