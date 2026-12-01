module market_broken_ffp_embargo_off

// Broken variant: the fact tying the live embargo to a negative headroom is
// dropped, so a club with room can still read embargoed. The model must produce
// a counterexample for C-FFP-04.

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

fact someRoom { some s: Sanction | s.room >= 0 }

// C-FFP-04
assert C_FFP_04 { all s: Sanction | s.seasonNo > 0 implies
  ((s.embargo = Yes) iff (s.room < 0)) }

check C_FFP_04 for 3 Sanction, 4 Int
