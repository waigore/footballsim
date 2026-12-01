module market_broken_clearance_force_refuse
enum YesNo { Yes, No }
enum ClearState { ClearPending, ClearCleared, ClearRefused }
enum RegState { Registered, Ineligible, Pending }
sig Clearance {
  phase: one ClearState, enteredOpen: one YesNo, movedCash: one YesNo,
  registration: one RegState, forced: one YesNo, randomRefused: one YesNo, reRefused: one YesNo
}
fact bad { some c: Clearance | c.forced = Yes and
  (c.randomRefused = Yes or (c.enteredOpen = Yes and c.reRefused = Yes)) }
assert C_CLEAR_04 { all c: Clearance | c.forced = Yes implies
  (c.randomRefused = No and (c.enteredOpen = Yes implies c.reRefused = No)) }
check C_CLEAR_04 for 3 Clearance
