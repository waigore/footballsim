module market_broken_ffp_cup_league
enum YesNo { Yes, No }
enum FfpState { FfpClear, FfpBreach }
sig Sanction {
  room: one Int, seasonNo: one Int, embargo: one YesNo,
  pendingSeason: lone Int, pendingApplied: one YesNo, pendingVoided: one YesNo,
  storedState: one FfpState, newsRows: one Int
}
fact bad { some s: Sanction | some s.pendingSeason and (s.pendingSeason != plus[s.seasonNo, 1] or s.seasonNo = 0) }
assert C_FFP_09 { all s: Sanction | some s.pendingSeason implies
  (s.pendingSeason = plus[s.seasonNo, 1] and s.seasonNo > 0) }
check C_FFP_09 for 3 Sanction, 4 Int
