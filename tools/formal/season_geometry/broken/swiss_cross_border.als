module season_geometry_broken_swiss_cross_border

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}

sig Cup { entrants: set Club }

sig SwissRef {
  lieClub: one Club, lieInLeagues: set Club, swissCup: one Cup,
  suipPicks: set Club, lieSlot: one Club, champion: one Club
}

fact bad {
  all s: SwissRef |
    s.lieInLeagues = s.lieClub
      and no s.suipPicks & s.lieClub
      and s.lieSlot = s.lieClub
      and s.champion != s.lieClub
}

// C-GEOM-28
assert C_GEOM_28 {
  all s: SwissRef |
    s.lieInLeagues = s.lieClub
      and s.lieClub not in s.swissCup.entrants
      and no s.suipPicks & s.lieClub
      and s.lieSlot = s.lieClub
      and s.champion != s.lieClub
}

check C_GEOM_28 for 4 Club, 2 Cup, 2 SwissRef
