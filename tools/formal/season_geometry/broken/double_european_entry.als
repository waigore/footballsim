module season_geometry_broken_double_european_entry

// Broken variant: the one-live-entry fact is removed, so a club may hold two
// live European entries. The model must produce a counterexample for C-GEOM-02.

sig Club { europe: set Continental }

sig Continental {}

fact someDouble { some c: Club | #c.europe > 1 }

// C-GEOM-02
assert C_GEOM_02 { all c: Club | #c.europe <= 1 }

check C_GEOM_02 for 2 Club, 3 Continental
