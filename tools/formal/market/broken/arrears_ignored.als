module market_broken_arrears_ignored

// Broken variant: the month-tick fact that ties the persisted flag to the cash
// is removed, so a club can be red and read clear. The model must produce a
// counterexample for C-ARREARS-01.

enum YesNo { Yes, No }

sig Wallet { cash: one Int, inArrears: one YesNo, exempt: one YesNo }

fact someRed { some w: Wallet | w.cash < 0 }

// C-ARREARS-01
assert C_ARREARS_01 { all w: Wallet | (w.inArrears = Yes) iff (w.cash < 0) }

check C_ARREARS_01 for 3 Wallet, 4 Int
