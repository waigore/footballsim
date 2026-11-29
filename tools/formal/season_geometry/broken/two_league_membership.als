module season_geometry_broken_two_league_membership

// Broken variant: the single-membership fact is removed, so a club may sit in
// two league tiers at once. The model must produce a counterexample for
// C-GEOM-03.

sig Club { league: set League }

sig League {}

fact someTwo { some c: Club | #c.league > 1 }

// C-GEOM-03
assert C_GEOM_03 { all c: Club | #c.league <= 1 }

check C_GEOM_03 for 2 Club, 2 League
