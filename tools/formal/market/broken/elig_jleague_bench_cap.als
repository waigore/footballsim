module market_broken_elig_jleague_bench_cap

enum YesNo { Yes, No }

abstract sig JNation {}
one sig Japan extends JNation {}
sig PartnerNation extends JNation {}
sig OtherNation extends JNation {}

abstract sig JComp { jcap: lone Int }
one sig J1, J2 extends JComp {}
sig JCup extends JComp {}

sig JPlayer { jnat: one JNation }

sig JSheet {
  jcomp: one JComp,
  starters: set JPlayer,
  bench: set JPlayer,
  short: one YesNo
}

fun jforeign[ps: set JPlayer]: set JPlayer { ps & jnat.OtherNation }

fact jcaps { J1.jcap = 5 and J2.jcap = 4 and no JCup.jcap }

fact jsheets { all s: JSheet | no (s.starters & s.bench) }

fact bad {
  all s: JSheet | (some s.jcomp.jcap and s.short = No) implies
    (#jforeign[s.starters] <= s.jcomp.jcap and #jforeign[s.bench] <= s.jcomp.jcap)
}

assert C_ELIG_21 {
  J1.jcap = 5 and J2.jcap = 4 and no JCup.jcap and
  (all s: JSheet | (some s.jcomp.jcap and s.short = No) implies
    #jforeign[s.starters + s.bench] <= s.jcomp.jcap)
}

check C_ELIG_21 for 3 but 2 PartnerNation, 1 OtherNation, 4 JComp, 2 JCup, 8 JPlayer, 2 JSheet, 5 Int
