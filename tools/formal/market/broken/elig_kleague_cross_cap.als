module market_broken_elig_kleague_cross_cap

abstract sig KComp {}
one sig K1, K2, KCup extends KComp {}

abstract sig KStage {}
one sig KLeagueDay, KCross extends KStage {}

abstract sig KSheet {
  kcomp: one KComp, ktier: lone KComp, kstage: one KStage,
  kforeign: one Int, khome: one Int
}
lone sig KSheetA, KSheetB, KSheetC extends KSheet {}

fun kcap[c: KComp]: set Int { c = K1 => 5 else (c = K2 => 4 else none) }

fun kceil[cap: Int, home: Int]: Int { minus[7, home] > cap => minus[7, home] else cap }

fact ksheets { all s: KSheet | s.kforeign >= 0 and s.khome >= 0 and s.khome <= 20 }

fact bad {
  all s: KSheet | s.kcomp = K1 and s.kstage = KLeagueDay implies
    s.kforeign <= kceil[5, s.khome]
  all s: KSheet | s.kcomp = K2 implies s.kforeign <= kceil[4, s.khome]
  all s: KSheet | s.kcomp = KCup and some s.ktier and some kcap[s.ktier] implies
    s.kforeign <= kceil[kcap[s.ktier], s.khome]
}

assert C_ELIG_22 {
  all s: KSheet | s.kstage = KCross implies s.kforeign <= kceil[4, s.khome]
  all s: KSheet | (s.kcomp = K1 and s.kstage = KLeagueDay) implies
    s.kforeign <= kceil[5, s.khome]
  all s: KSheet | s.kcomp = K2 implies s.kforeign <= kceil[4, s.khome]
  all s: KSheet | (s.kcomp = KCup and s.ktier = K1) implies
    s.kforeign <= kceil[5, s.khome]
  all s: KSheet | (s.kcomp = KCup and s.ktier = K2) implies
    s.kforeign <= kceil[4, s.khome]
}

check C_ELIG_22 for 3 KSheet, 8 Int
