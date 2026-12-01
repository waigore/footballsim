module fouls_ordinary_takes_red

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
  behind: set Opp,
  card: one Card
}

pred dogso[f: Foul] {
  f.advanced = Yes and #f.behind <= 1
}

// C-FOUL-04 — lets an ordinary foul take the straight-red path.
assert C_FOUL_04 {
  all f: Foul | not dogso[f] implies f.card != RedSecond
}

check C_FOUL_04 for 3 Foul, 3 Opp
