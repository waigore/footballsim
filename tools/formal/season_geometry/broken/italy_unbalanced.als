module season_geometry_broken_italy_unbalanced

// Broken variant: the Italian cascade equal-size fact is removed, so an
// Italian link may promote and relegate different numbers of clubs. The model
// must produce a counterexample for C-GEOM-29.

sig Club {}

sig League {}

sig Link { top: one League, bottom: one League, promotes: set Club, relegates: set Club }

sig ItalyLink extends Link {}

fact someUnequal { some k: ItalyLink | #k.promotes != #k.relegates }

// C-GEOM-29
assert C_GEOM_29 { all k: ItalyLink | #k.promotes = #k.relegates }

check C_GEOM_29 for 3 Club, 2 League, 2 Link, 2 ItalyLink
