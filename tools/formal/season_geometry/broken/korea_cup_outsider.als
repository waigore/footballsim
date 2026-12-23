module season_geometry_broken_korea_cup_outsider

sig Club {}

sig KorCup {
  entrants: set Club, stubs: set Club, kl1: set Club, kl2: set Club,
  r1: set Club, r2: set Club, r3: set Club, r16: set Club
}

fact bad {
  all k: KorCup | disj[k.stubs, k.kl1, k.kl2] and k.r1 in k.stubs and k.r2 = k.kl2
    and k.r3 in k.kl1 and #k.r16 <= 4
    and k.entrants = k.r1 + k.r2 + k.r3 + k.r16
}

assert C_GEOM_23 {
  all k: KorCup | k.entrants - k.stubs in k.kl1 + k.kl2 and no k.r1 & (k.kl1 + k.kl2)
    and (all c: k.kl1 | one c & (k.r3 + k.r16)) and #k.r16 <= 4
}

check C_GEOM_23 for 8 Club, 1 KorCup
