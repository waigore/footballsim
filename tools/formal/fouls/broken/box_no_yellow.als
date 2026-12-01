module fouls_box_no_yellow

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Card {}
one sig NoneCard extends Card {}
one sig Yellow extends Card {}
one sig RedSecond extends Card {}
one sig Red extends Card {}

sig Opp {
  keeper: one Bool
}

sig Foul {
  advanced: one Bool,
  inBox: one Bool,
  behind: set Opp,
  penalty: one Bool,
  card: one Card,
  alreadyBooked: one Bool
}

pred dogso[f: Foul] {
  f.advanced = Yes and #f.behind <= 1
}

// C-FOUL-02 — drops the yellow: a first-time last-man foul in the box may be
// booked red instead of yellow.
assert C_FOUL_02 {
  all f: Foul |
    dogso[f] and f.inBox = Yes implies
      (f.penalty = Yes and
        ((f.alreadyBooked = Yes implies f.card = RedSecond) and
         (f.alreadyBooked = No implies f.card = Red)))
}

check C_FOUL_02 for 3 Foul, 3 Opp
