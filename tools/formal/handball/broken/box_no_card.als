module handball_box_no_card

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
    (h.inBox = Yes and h.keeper = No) implies h.card = Yellow
}

check C_HANDBALL_02 for 3 Handling
