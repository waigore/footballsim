module season_geometry_broken_nz_asian_band

// Broken variant: the Australian-only fact is removed, so a New Zealand club may
// hold an Asian band. The model must produce a counterexample for C-GEOM-19.

sig Club {}

sig NzClub extends Club {}

sig AsianBand { holders: set Club }

fact someNz { some b: AsianBand | some b.holders & NzClub }

// C-GEOM-19
assert C_GEOM_19 { all b: AsianBand | no b.holders & NzClub }

check C_GEOM_19 for 2 Club, 1 AsianBand
