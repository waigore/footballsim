module season_geometry_broken_split_cross_half

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}

sig League {
  active: one Bool,
  members: set Club,
  designed: set Club
}

sig SplitLeague extends League {
  topHalf: set Club,
  bottomHalf: set Club
}

fact someActive { some s: SplitLeague | s.active = True }

fact someOverlap {
  some s: SplitLeague |
    s.active = True and
      (some (s.topHalf & s.bottomHalf) or s.topHalf + s.bottomHalf != s.members)
}

// C-GEOM-12
assert C_GEOM_12 {
  all s: SplitLeague |
    s.active = True implies
      (s.topHalf + s.bottomHalf = s.members and no (s.topHalf & s.bottomHalf))
}

check C_GEOM_12 for 12 Club, 2 League, 2 SplitLeague
