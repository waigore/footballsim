module fouls

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Card {}
one sig NoneCard extends Card {}
one sig Yellow extends Card {}
one sig RedSecond extends Card {}
one sig Red extends Card {}

// One opponent between the victim and the goal line. The keeper counts: a
// behind set that holds the keeper and an outfielder is already two.
sig Opp {
  keeper: one Bool
}

// One failed challenge: how far advanced the victim was, whether it landed in
// the defender's own box, who was goal-side of the victim, the restart it
// produced and the card shown.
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

fact foul01 {
  all f: Foul |
    dogso[f] and f.inBox = No implies (f.card = Red and f.penalty = No)
}

fact foul02 {
  all f: Foul |
    dogso[f] and f.inBox = Yes implies
      (f.penalty = Yes and
        ((f.alreadyBooked = Yes implies f.card = RedSecond) and
         (f.alreadyBooked = No implies f.card = Yellow)))
}

fact foul04 {
  all f: Foul | not dogso[f] implies f.card != Red
}

// C-FOUL-01
assert C_FOUL_01 {
  all f: Foul |
    dogso[f] and f.inBox = No implies (f.card = Red and f.penalty = No)
}

// C-FOUL-02
assert C_FOUL_02 {
  all f: Foul |
    dogso[f] and f.inBox = Yes implies
      (f.penalty = Yes and
        ((f.alreadyBooked = Yes implies f.card = RedSecond) and
         (f.alreadyBooked = No implies f.card = Yellow)))
}

// C-FOUL-03
assert C_FOUL_03 {
  all f: Foul | dogso[f] iff (f.advanced = Yes and #f.behind <= 1)
  all o: Opp | o.keeper = Yes or o.keeper = No
}

// C-FOUL-04
assert C_FOUL_04 {
  all f: Foul | not dogso[f] implies f.card != Red
}

check C_FOUL_01 for 3 Foul, 3 Opp
check C_FOUL_02 for 3 Foul, 3 Opp
check C_FOUL_03 for 3 Foul, 3 Opp
check C_FOUL_04 for 3 Foul, 3 Opp

run sanity {
  some f: Foul | f.inBox = No and dogso[f] and f.card = Red
  some f: Foul | f.inBox = Yes and dogso[f] and f.card = Yellow
  some f: Foul | f.inBox = Yes and dogso[f] and f.card = RedSecond
  some f: Foul | not dogso[f] and f.card = NoneCard
} for 4 Foul, 3 Opp
