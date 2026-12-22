module season_geometry_broken_nz_cup_entrant

// Broken variant: the no-New-Zealand fact is removed, so a New Zealand club may
// enter the Australia Cup. The model must produce a counterexample for C-GEOM-17.

sig Club {}

sig NzClub extends Club {}

sig AusCup { entrants: set Club }

fact someNz { some cup: AusCup | some cup.entrants & NzClub }

// C-GEOM-17
assert C_GEOM_17 { all cup: AusCup | no cup.entrants & NzClub }

check C_GEOM_17 for 2 Club, 1 AusCup
