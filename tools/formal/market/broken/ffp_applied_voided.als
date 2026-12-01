module market_broken_ffp_applied_voided
enum YesNo { Yes, No }
enum FfpState { FfpClear, FfpBreach }
sig Sanction {
  room: one Int, seasonNo: one Int, embargo: one YesNo,
  pendingSeason: lone Int, pendingApplied: one YesNo, pendingVoided: one YesNo,
  storedState: one FfpState, newsRows: one Int
}
fact bad { some s: Sanction | some s.pendingSeason and s.pendingApplied = Yes and s.pendingVoided = Yes }
assert C_FFP_07 { all s: Sanction | (some s.pendingSeason and s.pendingApplied = Yes)
  implies (s.pendingVoided = No) }
check C_FFP_07 for 3 Sanction, 4 Int
