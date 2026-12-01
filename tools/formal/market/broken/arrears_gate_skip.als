module market_broken_arrears_gate_skip
enum YesNo { Yes, No }
enum GateCode { GateOk, GateArrears }
sig Wallet { cash: one Int, inArrears: one YesNo, exempt: one YesNo, gate: one GateCode }
fact bad { some w: Wallet | w.inArrears = Yes and w.gate = GateOk and w.exempt = No }
assert C_ARREARS_02 {
  all w: Wallet | w.inArrears = Yes implies (w.gate = GateArrears or w.exempt = Yes)
}
check C_ARREARS_02 for 3 Wallet, 4 Int
