module fouls_cover_skips_keeper

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Card {}
one sig NoneCard extends Card {}
one sig Yellow extends Card {}
one sig RedSecond extends Card {}
one sig Red extends Card {}

sig Opp {}

sig Foul {
  advanced: one Bool,
  behind: set Opp,
  keeperBehind: one Bool,
  card: one Card
}

// C-FOUL-03 — counts only the outfield behind the victim; the keeper is
// dropped from the covering count, so one outfielder plus the keeper still
// reads as a last-man foul and takes the straight red.
assert C_FOUL_03 {
  all f: Foul |
    (f.advanced = Yes and #f.behind <= 1 and f.keeperBehind = No) implies f.card = Red
}

check C_FOUL_03 for 3 Foul, 3 Opp
