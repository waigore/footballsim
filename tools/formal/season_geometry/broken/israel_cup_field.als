module season_geometry_broken_israel_cup_field

sig Club {}

sig IsraeliCup {
  entrants: set Club,
  stubs: set Club,
  league: set Club
}

fact overlappingPool {
  some c: IsraeliCup |
    #c.stubs = 3 and #c.league = 2 and some (c.stubs & c.league)
      and c.entrants = c.stubs + c.league
}

// C-GEOM-05
assert C_GEOM_05 {
  all c: IsraeliCup |
    #c.stubs = 3 and #c.league = 2 implies
      (disj[c.stubs, c.league] and c.entrants = c.stubs + c.league
        and #c.entrants = 5)
}

check C_GEOM_05 for 5 Club, 1 IsraeliCup
