module handball_outside_box_card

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
  card: one Card
}

// C-HANDBALL-02
assert C_HANDBALL_02 {
  all h: Handling | h.inBox = No implies h.card = NoneCard
}

check C_HANDBALL_02 for 3 Handling
