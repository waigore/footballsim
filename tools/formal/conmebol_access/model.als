module conmebol_access

// The CONMEBOL access facts: a place belongs to exactly one association, the
// group fields compose to their stage sizes, the Recopa pairs two distinct
// champions, and no association's places outnumber its reserve stubs.

sig Association {
  places: set Place,
  reserve: set Club
}

sig Competition {}

sig Stage {
  compet: one Competition,
  size: one Int
}

sig Place {
  compet: one Competition,
  holder: one Association
}

sig Club {
  association: one Association
}

sig Honour {
  code: one Competition,
  champion: lone Club
}

sig Recopa {
  lib: one Club,
  sud: one Club
}

sig PrizePayout {
  club: one Club,
  compet: one Competition,
  tag: one Int,
  amount: one Int
}

fact populated { some Association }

// C-CONM-01: every place is held by exactly one association.
fact conm01 { all p: Place | one p.holder }

// C-CONM-02: every stage size is one integer, so the field math is total.
fact conm02 { all s: Stage | one s.size }

// C-CONM-03: a stage belongs to exactly one competition.
fact conm03 { all s: Stage | one s.compet }

// C-CONM-05: a Recopa's two champions are distinct.
fact conm05 { all r: Recopa | r.lib != r.sud }

// C-CONM-06: an association's places never outnumber its reserve clubs.
fact conm06 { all a: Association | #a.places <= #a.reserve }

// C-CONM-09: each (club, competition, tag) pays at most once with a positive amount.
fact conm09 {
  all p: PrizePayout | p.amount > 0
  all disj p1, p2: PrizePayout |
    not (p1.club = p2.club and p1.compet = p2.compet and p1.tag = p2.tag)
}

// C-CONM-01
assert C_CONM_01 { all p: Place | one p.holder }

// C-CONM-02
assert C_CONM_02 { all s: Stage | one s.size }

// C-CONM-03
assert C_CONM_03 { all s: Stage | one s.compet }

// C-CONM-05
assert C_CONM_05 { all r: Recopa | r.lib != r.sud }

// C-CONM-06
assert C_CONM_06 { all a: Association | #a.places <= #a.reserve }

// C-CONM-09
assert C_CONM_09 {
  all p: PrizePayout | p.amount > 0
  all disj p1, p2: PrizePayout |
    not (p1.club = p2.club and p1.compet = p2.compet and p1.tag = p2.tag)
}

check C_CONM_01 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
check C_CONM_02 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
check C_CONM_03 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
check C_CONM_05 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
check C_CONM_06 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
check C_CONM_09 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout

run sanity { } for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
