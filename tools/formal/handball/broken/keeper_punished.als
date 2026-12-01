module handball_keeper_punished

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
  penalty: one Bool,
  card: one Card
}

// C-HANDBALL-03
assert C_HANDBALL_03 {
  all h: Handling |
    (h.keeper = Yes and h.inBox = Yes) implies (h.penalty = No and h.card = NoneCard)
}

check C_HANDBALL_03 for 3 Handling
