module season_geometry_broken_israel_split_band

sig Club {}

sig IsraeliSplit {
  members: set Club,
  topHalf: set Club,
  bottomHalf: set Club,
  topLegs: one Int,
  bottomLegs: one Int
}

fact overlappingBands {
  some s: IsraeliSplit |
    #s.topHalf = 6 and #s.bottomHalf = 8 and s.members = s.topHalf + s.bottomHalf
      and s.topLegs = 2 and s.bottomLegs = 1
      and some (s.topHalf & s.bottomHalf)
}

// C-GEOM-12
assert C_GEOM_12 {
  all s: IsraeliSplit |
    disj[s.topHalf, s.bottomHalf] and s.topHalf + s.bottomHalf = s.members
}

check C_GEOM_12 for 14 Club, 1 IsraeliSplit
