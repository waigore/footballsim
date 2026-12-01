module market_broken_mystery_kind
enum LedgerKind { CashFee, CashAgent, Amortisation, NonCash }
enum YesNo { Yes, No }
sig Row { kind: one LedgerKind, amount: one Int, movesCash: one YesNo }
fact bad { some r: Row | r.movesCash = Yes and r.kind = Amortisation }
assert C_MONEY_01 {
  all r: Row |
    ((r.movesCash = Yes) iff (r.kind in CashFee + CashAgent)) and
    ((r.kind = Amortisation) implies r.amount >= 0)
}
check C_MONEY_01 for 3 Row, 4 Int
