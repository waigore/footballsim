module season_geometry_broken_korea_cup_outsider

sig Club {}

sig KorCup {
  entrants: set Club, stubs: set Club, kl1: set Club, kl2: set Club, r32: set Club
}

fact bad {
  all k: KorCup | k.entrants = k.r32 and k.r32 in (k.stubs + k.kl1 + k.kl2)
    and some k.stubs & k.kl1
}

assert C_GEOM_23 {
  all k: KorCup | k.entrants = k.stubs + k.kl1 + k.kl2
    and disj[k.stubs, k.kl1, k.kl2]
    and (all c: k.kl1 + k.kl2 | one c & k.r32)
    and no k.stubs & (k.kl1 + k.kl2)
}

check C_GEOM_23 for 8 Club, 1 KorCup
