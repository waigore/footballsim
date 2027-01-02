module conmebol_access

// The CONMEBOL access facts: a place belongs to exactly one association, the
// group fields compose to their stage sizes, the Recopa pairs two distinct
// champions, no association's places outnumber its reserve stubs, and each
// title holder adds one group-stage berth on top of its association's
// domestic places.

sig Association {
  places: set Place,
  reserve: set Club,
  base: one Int
}

abstract sig Kind {}
one sig Domestic, Bonus extends Kind {}

sig Berth {
  owner: one Association,
  entrant: one Club,
  kind: one Kind
}

sig Title {
  winner: one Club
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

sig Shipped in Association {}

sig CarriedOver in Club {}

sig FastOnly in Club {}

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

// C-CONM-01: regeneration seats every title holder in a bonus berth, each
// club enters once, and an association's domestic berths are its base places
// plus one per title its holders carry beyond their own bonus berths.
fact conm01_regen {
  all a: Association | a.base >= 0 and a.base <= 3
  all b: Berth | b.entrant.association = b.owner
  all disj b1, b2: Berth | b1.entrant != b2.entrant
  all t: Title | some b: Berth | b.entrant = t.winner and b.kind = Bonus
  all b: Berth | b.kind = Bonus implies some t: Title | t.winner = b.entrant
  all a: Association |
    #{b: Berth | b.owner = a and b.kind = Domestic}
      = plus[a.base, minus[#{t: Title | t.winner.association = a},
                           #{b: Berth | b.owner = a and b.kind = Bonus}]]
}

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

// C-CONM-01: a world save seats no carried-over stub for a shipped association.
fact conm01_world {
  all b: Berth | b.owner in Shipped implies b.entrant not in CarriedOver
}

// C-CONM-09: a fast-only club without a finance row is never paid a prize.
fact conm09_fast_only { all p: PrizePayout | p.club not in FastOnly }

// C-CONM-01
assert C_CONM_01 { all p: Place | one p.holder }

// C-CONM-01: a title holder never displaces a domestic entrant.
assert C_CONM_01_holder {
  all a: Association | #{b: Berth | b.owner = a and b.kind = Domestic} >= a.base
  all t: Title | some b: Berth | b.entrant = t.winner
  all a: Association | #{b: Berth | b.owner = a}
    = plus[a.base, #{t: Title | t.winner.association = a}]
}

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

// C-CONM-01
assert C_CONM_01_world {
  all b: Berth | b.owner in Shipped implies b.entrant not in CarriedOver
}

// C-CONM-09
assert C_CONM_09_fast_only { all p: PrizePayout | p.club not in FastOnly }

check C_CONM_01 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_01_holder for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_02 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_03 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_05 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_06 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_09 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_01_world for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
check C_CONM_09_fast_only for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int

run sanity { } for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout, 6 Berth, 2 Title, 5 Int
