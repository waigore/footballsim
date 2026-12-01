module market_broken_ffp_stacked_rows

// Broken variant: the fact that a pending row targets exactly the next season
// is dropped, so two rows can share one target season. The model must produce a
// counterexample for C-FFP-05.

enum YesNo { Yes, No }
enum FfpState { FfpClear, FfpBreach }

sig Sanction {
  room: one Int,
  seasonNo: one Int,
  embargo: one YesNo,
  pendingSeason: lone Int,
  pendingApplied: one YesNo,
  pendingVoided: one YesNo,
  storedState: one FfpState,
  newsRows: one Int
}

fact somePending { some s: Sanction | some s.pendingSeason }

// C-FFP-05
assert C_FFP_05 { all s: Sanction | some s.pendingSeason implies
  (s.pendingSeason = plus[s.seasonNo, 1]) }

check C_FFP_05 for 3 Sanction, 4 Int
