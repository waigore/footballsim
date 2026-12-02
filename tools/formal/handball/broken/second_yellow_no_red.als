module handball_second_yellow_no_red

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Card {}
one sig NoneCard extends Card {}
one sig Yellow extends Card {}
one sig RedSecond extends Card {}

sig Handling {
  keeper: one Bool,
  inBox: one Bool,
  card: one Card,
  alreadyBooked: one Bool
}

// C-HANDBALL-02
assert C_HANDBALL_02 {
  all h: Handling |
    (h.inBox = Yes and h.keeper = No and h.alreadyBooked = Yes) implies h.card = RedSecond
}

check C_HANDBALL_02 for 3 Handling
