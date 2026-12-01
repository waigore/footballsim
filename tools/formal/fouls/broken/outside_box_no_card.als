module fouls_outside_box_no_card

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
  card: one Card
}

pred dogso[f: Foul] {
  f.advanced = Yes and #f.behind <= 1
}

// C-FOUL-01
assert C_FOUL_01 {
  all f: Foul | dogso[f] and f.inBox = No implies f.card = NoneCard
}

check C_FOUL_01 for 3 Foul, 3 Opp
