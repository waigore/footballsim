module season_geometry_broken_unbalanced_pyramid

// Broken variant: the equal-size fact is removed, so a promotion and relegation
// pair may swap a different number of clubs each way. The model must produce a
// counterexample for C-GEOM-04.

sig Club {}

sig League {}

sig Link { top: one League, bottom: one League, promotes: set Club, relegates: set Club }

fact someUnequal { some k: Link | #k.promotes != #k.relegates }

// C-GEOM-04
assert C_GEOM_04 { all k: Link | #k.promotes = #k.relegates }

check C_GEOM_04 for 3 Club, 2 League, 2 Link
