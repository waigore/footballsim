module market_broken_clearance_pending_cash

// Broken variant: a deal held in clearance still posts cash and drops its
// pending registration, so the freeze the player reads is a lie. The model must
// produce a counterexample for C-CLEAR-01.

enum YesNo { Yes, No }
enum RegState { Registered, Ineligible, Pending }
enum ClearState { ClearPending, ClearCleared, ClearRefused }

sig Clearance {
  phase: one ClearState,
  movedCash: one YesNo,
  registration: one RegState
}

fact somePending { some c: Clearance | c.phase = ClearPending }

// C-CLEAR-01
assert C_CLEAR_01 { all c: Clearance | c.phase = ClearPending implies
  (c.movedCash = No and c.registration = Pending) }

check C_CLEAR_01 for 3 Clearance
