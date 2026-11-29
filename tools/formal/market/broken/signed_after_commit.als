module market_broken_signed_after_commit

// Broken variant: the atomicity fact is removed, so a cash row may outlive a
// deal that is not signed. The model must produce a counterexample for
// C-MONEY-02, or the negative proof is weaker than the code.

enum DealState { Agreed, Signed }
enum LedgerKind { CashFee, Amortisation }

sig Deal { state: one DealState }

sig Row {
  kind: one LedgerKind,
  deal: lone Deal
}

fact someCash { some r: Row | r.kind = CashFee }

// C-MONEY-02
assert C_MONEY_02 {
  all r: Row | r.kind = CashFee implies (some r.deal and r.deal.state = Signed)
}

check C_MONEY_02 for 3
