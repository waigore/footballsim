module afc_access

// The AFC access facts at a scaled-down field: each zone seats two ACL Elite
// league-stage and two preliminary entrants, one ACL Two group-stage entrant
// and one ACL Elite preliminary loser dropped into ACL Two; ACL Two's
// preliminary stage is lopsided (one West, none East). Fixtures before the
// Finals stay inside one zone, the Finals cross zones, every entrant belongs
// to an AFC association (a New Zealand club has none), no club enters twice,
// inactive associations enter only authored clubs, and every prize pays once.

abstract sig Zone {}
one sig West, East extends Zone {}

sig Association { zone: one Zone }
sig Active in Association {}

sig Club { assoc: lone Association }
sig Authored in Club {}

sig Shipped in Association {}

sig Archive in Club {}

sig FastOnly in Club {}

abstract sig Comp {}
one sig Elite, Two extends Comp {}

abstract sig Round {}
one sig PS, LS, GS, R16, QF, SF, F extends Round {}

sig Entry { club: one Club, comp: one Comp, round: one Round }

sig Drop { dclub: one Club }

sig Fixture { fcomp: one Comp, fround: one Round, host: one Club, guest: one Club }

sig Payout { pclub: one Club, pcomp: one Comp, tag: one Round, amount: one Int }

fun zoneOf[c: Club]: set Zone { c.assoc.zone }

fun seated[c: Comp, r: Round, z: Zone]: Int {
  #{e: Entry | e.comp = c and e.round = r and zoneOf[e.club] = z}
}

pred local[f: Fixture] {
  (f.fcomp = Elite and f.fround in PS + LS + R16)
    or (f.fcomp = Two and f.fround in PS + GS + R16 + QF + SF)
}

pred crossing[f: Fixture] {
  (f.fcomp = Elite and f.fround = QF) or (f.fcomp = Two and f.fround = F)
}

fact populated { some Fixture }

// C-AFC-01: ACL Elite seats exactly its league-stage and preliminary places per zone.
fact afc01 {
  all e: Entry | e.comp = Elite implies e.round in PS + LS
  all z: Zone | seated[Elite, LS, z] = 2 and seated[Elite, PS, z] = 2
}

// C-AFC-02: ACL Two seats its group-stage and lopsided preliminary places, and
// each zone receives exactly one ACL Elite preliminary loser.
fact afc02 {
  all e: Entry | e.comp = Two implies e.round in PS + GS
  all z: Zone | seated[Two, GS, z] = 1
  seated[Two, PS, West] = 1 and seated[Two, PS, East] = 0
  all d: Drop | some e: Entry | e.comp = Elite and e.round = PS and e.club = d.dclub
  all disj d1, d2: Drop | d1.dclub != d2.dclub
  all z: Zone | #{d: Drop | zoneOf[d.dclub] = z} = 1
}

// C-AFC-03: a fixture before the Finals pairs two clubs of one zone.
fact afc03 { all f: Fixture | local[f] implies one zoneOf[f.host] and zoneOf[f.host] = zoneOf[f.guest] }

// C-AFC-04: the ACL Elite quarter-finals and the ACL Two final are East v West.
fact afc04 {
  all f: Fixture | crossing[f] implies
    one zoneOf[f.host] and one zoneOf[f.guest] and zoneOf[f.host] != zoneOf[f.guest]
}

// C-AFC-05: every entrant and every fixture side belongs to an AFC association.
fact afc05 {
  all e: Entry | one e.club.assoc
  all f: Fixture | one f.host.assoc and one f.guest.assoc
}

// C-AFC-06: no club enters twice and an inactive association enters authored clubs.
fact afc06 {
  all disj e1, e2: Entry | e1.club != e2.club
  all e: Entry | e.club.assoc not in Active implies e.club in Authored
}

// C-AFC-07: each (club, competition, payment) pays once and always a positive amount.
fact afc07 {
  all p: Payout | p.amount > 0
  all disj p1, p2: Payout |
    not (p1.pclub = p2.pclub and p1.pcomp = p2.pcomp and p1.tag = p2.tag)
}

// C-AFC-06: a world save enters archive clubs for a shipped association.
fact afc06_world {
  all e: Entry | e.club.assoc in Shipped implies e.club in Archive
}

// C-AFC-07: a fast-only club with no finance row is never paid a prize.
fact afc07_fast_only { all p: Payout | p.pclub not in FastOnly }

// C-AFC-01
assert C_AFC_01 { all z: Zone | seated[Elite, LS, z] = 2 and seated[Elite, PS, z] = 2 }

// C-AFC-02
assert C_AFC_02 {
  all z: Zone | seated[Two, GS, z] = 1 and #{d: Drop | zoneOf[d.dclub] = z} = 1
  all d: Drop | some e: Entry | e.comp = Elite and e.round = PS and e.club = d.dclub
}

// C-AFC-03
assert C_AFC_03 { all f: Fixture | local[f] implies zoneOf[f.host] = zoneOf[f.guest] }

// C-AFC-04
assert C_AFC_04 { all f: Fixture | crossing[f] implies zoneOf[f.host] != zoneOf[f.guest] }

// C-AFC-05
assert C_AFC_05 { all e: Entry | some e.club.assoc }

// C-AFC-06
assert C_AFC_06 {
  all disj e1, e2: Entry | e1.club != e2.club
  all e: Entry | e.club.assoc not in Active implies e.club in Authored
}

// C-AFC-07
assert C_AFC_07 {
  all p: Payout | p.amount > 0
  all disj p1, p2: Payout |
    not (p1.pclub = p2.pclub and p1.pcomp = p2.pcomp and p1.tag = p2.tag)
}

// C-AFC-06
assert C_AFC_06_world {
  all e: Entry | e.club.assoc in Shipped implies e.club in Archive
}

// C-AFC-07
assert C_AFC_07_fast_only { all p: Payout | p.pclub not in FastOnly }

check C_AFC_01 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_02 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_03 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_04 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_05 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_06 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_07 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_06_world for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
check C_AFC_07_fast_only for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int

run sanity { some Drop and some Payout } for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
