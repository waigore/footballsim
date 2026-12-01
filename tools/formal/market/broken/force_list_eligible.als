module market_broken_force_list_eligible
enum DealState { Proposed, Agreed, Signed, Failed }
enum RegState { Registered, Ineligible, Pending }
enum ForceCheck { WindowCheck, ClubCheck, Terms, Consent, Cash, Wage, Ffp, List }
sig ForceStamp { overrides: set ForceCheck }
sig Registration { state: one RegState }
sig Deal { state: one DealState, forced: lone ForceStamp, registration: lone Registration }
fact bad { some d: Deal | some d.forced and List in d.forced.overrides and
  (d.state != Signed or no d.registration or d.registration.state != Ineligible) }
assert C_FORCE_03 {
  all d: Deal | some d.forced and List in d.forced.overrides implies
    (d.state = Signed and some d.registration and d.registration.state = Ineligible)
}
check C_FORCE_03 for 3 Deal, 2 ForceStamp, 2 Registration
