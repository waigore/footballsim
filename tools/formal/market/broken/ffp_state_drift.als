module market_broken_ffp_state_drift

// Broken variant: the fact tying the stored state token to the live headroom is
// dropped, so a club can read clear while over the line. The model must produce
// a counterexample for C-FFP-11.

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

fact someState { some s: Sanction | s.storedState = FfpClear }

// C-FFP-11
assert C_FFP_11 { all s: Sanction |
  ((s.storedState = FfpBreach) iff (s.room < 0)) }

check C_FFP_11 for 3 Sanction, 4 Int
