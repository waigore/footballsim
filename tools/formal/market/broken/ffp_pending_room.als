module market_broken_ffp_pending_room
enum YesNo { Yes, No }
enum FfpState { FfpClear, FfpBreach }
sig Sanction {
  room: one Int, seasonNo: one Int, embargo: one YesNo,
  pendingSeason: lone Int, pendingApplied: one YesNo, pendingVoided: one YesNo,
  storedState: one FfpState, newsRows: one Int
}
fact bad { some s: Sanction | some s.pendingSeason and (s.room >= 0 or s.pendingVoided = Yes) }
assert C_FFP_10 { all s: Sanction | some s.pendingSeason implies
  (s.room < 0 and s.pendingVoided = No) }
check C_FFP_10 for 3 Sanction, 4 Int
