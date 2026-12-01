module market_broken_force_closed_window
enum YesNo { Yes, No }
enum ForceCheck { WindowCheck, ClubCheck, Terms, Consent, Cash, Wage, Ffp, List }
sig ForceStamp { overrides: set ForceCheck }
sig Deal { windowOpen: one YesNo, forced: lone ForceStamp }
fact bad { some d: Deal | some d.forced and d.windowOpen = No }
assert C_FORCE_01 { all d: Deal | some d.forced implies d.windowOpen = Yes }
check C_FORCE_01 for 3 Deal, 2 ForceStamp
