module market_broken_ffp_season_zero_pending
enum YesNo { Yes, No }
enum FfpState { FfpClear, FfpBreach }
sig Sanction {
  room: one Int, seasonNo: one Int, embargo: one YesNo,
  pendingSeason: lone Int, pendingApplied: one YesNo, pendingVoided: one YesNo,
  storedState: one FfpState, newsRows: one Int
}
fact bad { some s: Sanction | s.seasonNo = 0 and some s.pendingSeason }
assert C_FFP_06 { all s: Sanction | s.seasonNo = 0 implies no s.pendingSeason }
check C_FFP_06 for 3 Sanction, 4 Int
