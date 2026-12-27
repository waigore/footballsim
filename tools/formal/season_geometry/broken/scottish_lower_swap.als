module season_geometry_broken_scottish_lower_swap

// Broken variant: a lower-tier final win promotes one club without sending
// the upper tier's 9th down, so the conditional swap is not equal. The model
// must produce a counterexample for C-GEOM-30.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}

sig ScottishLower {
  upperNinth: one Club, lowerSecond: one Club, lowerThird: one Club, lowerFourth: one Club,
  lowerWin: one Bool, promotes: set Club, relegates: set Club
}

fact bad {
  all s: ScottishLower |
    disj[s.upperNinth, s.lowerSecond, s.lowerThird, s.lowerFourth]
      and (s.lowerWin = True implies (#s.promotes = 1
        and s.promotes in s.lowerSecond + s.lowerThird + s.lowerFourth
        and no s.relegates))
      and (s.lowerWin = False implies (no s.promotes and s.relegates = s.upperNinth))
}

// C-GEOM-30
assert C_GEOM_30 {
  all s: ScottishLower |
    #s.promotes = #s.relegates
      and (s.lowerWin = False implies no s.promotes)
      and (s.lowerWin = True implies (s.relegates = s.upperNinth and #s.promotes = 1))
}

check C_GEOM_30 for 4 Club, 1 ScottishLower
