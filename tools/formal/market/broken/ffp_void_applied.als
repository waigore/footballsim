module market_broken_ffp_void_applied

// Broken variant: the fact that a voided row is never applied is dropped, so a
// cleared row can still bite. The model must produce a counterexample for
// C-FFP-08.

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

fact someVoided { some s: Sanction | s.pendingVoided = Yes }

// C-FFP-08
assert C_FFP_08 { all s: Sanction | (s.pendingVoided = Yes) implies
  (s.pendingApplied = No) }

check C_FFP_08 for 3 Sanction, 4 Int
