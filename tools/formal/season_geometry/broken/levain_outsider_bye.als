module season_geometry_broken_levain_outsider_bye

// Broken variant: the Levain Cup bye no longer has to be a J1 club, so a J2
// club may skip the first round. The model must produce a counterexample for
// C-GEOM-20.

sig Club {}

sig StubClub extends Club {}

sig EmperorCup { entrants: set Club, firstRound: set Club }

sig LevainCup { entrants: set Club, byes: set Club, topFlight: set Club }

fact bad {
  (all e: EmperorCup | e.firstRound in StubClub & e.entrants)
  and (all l: LevainCup | l.byes in l.entrants and #l.byes <= 4 and no l.byes & StubClub)
}

// C-GEOM-20
assert C_GEOM_20 {
  (all e: EmperorCup | e.firstRound in StubClub)
  and (all l: LevainCup | l.byes in l.topFlight and #l.byes <= 4)
}

check C_GEOM_20 for 6 Club, 1 EmperorCup, 1 LevainCup, 5 Int
