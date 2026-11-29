module season_geometry_broken_cup_double_entry

// Broken variant: the one-round-per-club fact is removed, so a club may enter a
// cup in two rounds. The model must produce a counterexample for C-GEOM-05.

sig Club {}

sig Cup { rounds: Club -> set Round }

sig Round {}

fact someDouble { some cup: Cup | some c: Club | #(cup.rounds[c]) > 1 }

// C-GEOM-05
assert C_GEOM_05 { all cup: Cup | all c: Club | #(cup.rounds[c]) <= 1 }

check C_GEOM_05 for 2 Club, 1 Cup, 2 Round
