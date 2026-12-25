module afc_access

// C-AFC-02 broken: a zone may lose its ACL Elite preliminary loser.
abstract sig Zone {}
one sig West, East extends Zone {}

sig Association { zone: one Zone }
sig Active in Association {}

sig Club { assoc: lone Association }
sig Authored in Club {}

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

fact afc01 {
  all e: Entry | e.comp = Elite implies e.round in PS + LS
  all z: Zone | seated[Elite, LS, z] = 2 and seated[Elite, PS, z] = 2
}

fact afc02 {
  all e: Entry | e.comp = Two implies e.round in PS + GS
  all z: Zone | seated[Two, GS, z] = 1
  seated[Two, PS, West] = 1 and seated[Two, PS, East] = 0
  all d: Drop | some e: Entry | e.comp = Elite and e.round = PS and e.club = d.dclub
  all disj d1, d2: Drop | d1.dclub != d2.dclub
  all z: Zone | #{d: Drop | zoneOf[d.dclub] = z} <= 1
}

fact afc03 { all f: Fixture | local[f] implies one zoneOf[f.host] and zoneOf[f.host] = zoneOf[f.guest] }

fact afc04 {
  all f: Fixture | crossing[f] implies
    one zoneOf[f.host] and one zoneOf[f.guest] and zoneOf[f.host] != zoneOf[f.guest]
}

fact afc05 {
  all e: Entry | one e.club.assoc
  all f: Fixture | one f.host.assoc and one f.guest.assoc
}

fact afc06 {
  all disj e1, e2: Entry | e1.club != e2.club
  all e: Entry | e.club.assoc not in Active implies e.club in Authored
}

fact afc07 {
  all p: Payout | p.amount > 0
  all disj p1, p2: Payout |
    not (p1.pclub = p2.pclub and p1.pcomp = p2.pcomp and p1.tag = p2.tag)
}

// C-AFC-02
assert C_AFC_02 {
  all z: Zone | seated[Two, GS, z] = 1 and #{d: Drop | zoneOf[d.dclub] = z} = 1
  all d: Drop | some e: Entry | e.comp = Elite and e.round = PS and e.club = d.dclub
}

check C_AFC_02 for 12 Club, 12 Entry, 4 Association, 3 Drop, 3 Fixture, 3 Payout, 5 Int
