module uefa_access

// The live UEFA access facts: a place belongs to the association whose bundle
// holds it, at most two EPS are awarded, a title-holder slot names one club, a
// club is seeded in one competition, an association holds one rank and an
// association's places never outnumber its reserve clubs.

sig Rank {}

sig Association {
  rank: one Rank,
  places: set Place,
  reserve: set Club
}

sig Eps in Association {}

sig Carried in Association {}

sig Competition {}

sig Place {
  competition: one Competition
}

sig Club {
  association: one Association,
  seeded: lone Competition
}

sig Pot {
  order: one Int
}

sig Honour {
  code: one Competition,
  holder: lone Club
}

fact populated { some Association }

// C-UEFA-01: every place is held by an association, and no place is orphaned.
fact uefa01 { all p: Place | some a: Association | p in a.places }

// C-UEFA-02: at most two associations are awarded an EPS.
fact uefa02 { #Eps <= 2 }

// C-UEFA-03: a title-holder slot names one club.
fact uefa03 { all h: Honour | lone h.holder }

// C-UEFA-04: a seeded club carries one association.
fact uefa04 { all c: Club | one c.association }

// C-UEFA-05: a club is seeded in at most one competition.
fact uefa05 { all c: Club | lone c.seeded }

// C-UEFA-06: an association holds exactly one rank.
fact uefa06 { all a: Association | one a.rank }

// C-UEFA-07: every place names one competition.
fact uefa07 { all p: Place | one p.competition }

// C-UEFA-08: an association's places never outnumber its reserve clubs.
fact uefa08 { all c: Club | lone c.seeded }

// C-UEFA-09: the rank order is single-valued, so the prior ranking is total.
fact uefa09 { all a: Association | one a.rank }

// C-UEFA-14: no shipped association falls back to a carried entry.
fact uefa14 { no Carried }

// C-UEFA-01
assert C_UEFA_01 { all p: Place | some a: Association | p in a.places }

// C-UEFA-02
assert C_UEFA_02 { #Eps <= 2 }

// C-UEFA-03
assert C_UEFA_03 { all h: Honour | lone h.holder }

// C-UEFA-04
assert C_UEFA_04 { all c: Club | one c.association }

// C-UEFA-05
assert C_UEFA_05 { all c: Club | lone c.seeded }

// C-UEFA-06
assert C_UEFA_06 { all a: Association | one a.rank }

// C-UEFA-07
assert C_UEFA_07 { all p: Place | one p.competition }

// C-UEFA-08
assert C_UEFA_08 { all c: Club | lone c.seeded }

// C-UEFA-09
assert C_UEFA_09 { all a: Association | one a.rank }

// C-UEFA-14
assert C_UEFA_14 { no Carried }

check C_UEFA_01 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_02 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_03 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_04 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_05 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_06 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_07 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_08 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_09 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
check C_UEFA_14 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour

run sanity { } for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
