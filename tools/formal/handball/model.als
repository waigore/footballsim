module handball

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Card {}
one sig NoneCard extends Card {}
one sig Yellow extends Card {}
one sig RedSecond extends Card {}

// One arm-block: who handled, where, the restart it produced, its placement and
// the card shown. A keeper handling in his own area is not an offence.
sig Handling {
  keeper: one Bool,
  inBox: one Bool,
  penalty: one Bool,
  onMark: one Bool,
  card: one Card,
  alreadyBooked: one Bool
}

fact handball01 {
  all h: Handling |
    (h.inBox = Yes and h.keeper = No) implies (h.penalty = Yes and h.onMark = Yes)
}

fact handball02 {
  all h: Handling |
    (h.inBox = Yes and h.keeper = No) implies
      ((h.alreadyBooked = Yes implies h.card = RedSecond) and
       (h.alreadyBooked = No implies h.card = Yellow))
  all h: Handling | h.inBox = No implies h.card = NoneCard
}

fact handball03 {
  all h: Handling |
    (h.keeper = Yes and h.inBox = Yes) implies (h.penalty = No and h.card = NoneCard)
}

// C-HANDBALL-01
assert C_HANDBALL_01 {
  all h: Handling |
    (h.inBox = Yes and h.keeper = No) implies (h.penalty = Yes and h.onMark = Yes)
}

// C-HANDBALL-02
assert C_HANDBALL_02 {
  (all h: Handling |
    (h.inBox = Yes and h.keeper = No) implies
      ((h.alreadyBooked = Yes implies h.card = RedSecond) and
       (h.alreadyBooked = No implies h.card = Yellow))) and
  (all h: Handling | h.inBox = No implies h.card = NoneCard)
}

// C-HANDBALL-03
assert C_HANDBALL_03 {
  all h: Handling |
    (h.keeper = Yes and h.inBox = Yes) implies (h.penalty = No and h.card = NoneCard)
}

check C_HANDBALL_01 for 3 Handling
check C_HANDBALL_02 for 3 Handling
check C_HANDBALL_03 for 3 Handling

run sanity {
  some h: Handling | h.inBox = No and h.keeper = No and h.card = NoneCard
  some h: Handling | h.inBox = Yes and h.keeper = No and h.card = Yellow
  some h: Handling | h.inBox = Yes and h.keeper = Yes
} for 3 Handling
