module season_geometry_broken_spain_unbalanced

// Broken variant: the Spanish equal-size fact is removed, so a promotion and
// relegation pair may swap a different number of clubs each way. The model must
// produce a counterexample for C-GEOM-09.

sig Club {}

sig League {}

sig Link { top: one League, bottom: one League, promotes: set Club, relegates: set Club }

sig SpainLink extends Link {}

fact someUnequal { some k: SpainLink | #k.promotes != #k.relegates }

// C-GEOM-09
assert C_GEOM_09 { all k: SpainLink | #k.promotes = #k.relegates }

check C_GEOM_09 for 3 Club, 2 League, 2 Link, 2 SpainLink
