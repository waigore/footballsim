module market_broken_clearance_late_open
enum YesNo { Yes, No }
enum ClearState { ClearPending, ClearCleared, ClearRefused }
enum RegState { Registered, Ineligible, Pending }
sig Clearance {
  phase: one ClearState, enteredOpen: one YesNo, movedCash: one YesNo,
  registration: one RegState, forced: one YesNo, randomRefused: one YesNo, reRefused: one YesNo
}
fact bad { some c: Clearance | (c.phase = ClearPending and c.enteredOpen = No)
  or (c.enteredOpen = Yes and c.reRefused = Yes) }
assert C_CLEAR_02 { all c: Clearance |
  (c.phase = ClearPending implies c.enteredOpen = Yes) and
  (c.enteredOpen = Yes implies c.reRefused = No) }
check C_CLEAR_02 for 3 Clearance
