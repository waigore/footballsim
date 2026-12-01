module market_broken_force_window_reason
enum ForceCheck { WindowCheck, ClubCheck, Terms, Consent, Cash, Wage, Ffp, List }
sig ForceStamp { overrides: set ForceCheck }
fact bad { some f: ForceStamp | WindowCheck in f.overrides }
assert C_FORCE_02 {
  all f: ForceStamp | f.overrides in Consent + Cash + Wage + Ffp + List
}
check C_FORCE_02 for 3 ForceStamp
