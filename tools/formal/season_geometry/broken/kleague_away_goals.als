module season_geometry_broken_kleague_away_goals

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}

sig KTie {
  home: one Club, away: one Club, winner: lone Club,
  topSide: one Club, opener: one Club, level: one Bool,
  aggregate: lone Club, shootout: lone Club, awayGoals: lone Club
}

fact bad {
  all t: KTie | t.home != t.away and t.topSide in t.home + t.away
    and t.opener = (t.home + t.away) - t.topSide
    and t.aggregate + t.shootout + t.awayGoals in t.home + t.away
    and (t.level = False implies (one t.aggregate and t.winner = t.aggregate))
    and (t.level = True implies (no t.aggregate and one t.shootout and one t.awayGoals
      and t.winner = t.awayGoals))
}

assert C_GEOM_22 {
  all t: KTie | t.opener != t.topSide and t.winner in t.home + t.away
    and (t.level = True implies t.winner = t.shootout)
}

check C_GEOM_22 for 4 Club, 2 KTie
