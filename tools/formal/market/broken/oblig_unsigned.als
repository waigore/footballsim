module market_broken_oblig_unsigned
enum DealState { Proposed, Agreed, Signed, Failed }
enum DealKind { Permanent, Loan, LoanConverted }
sig Deal { kind: one DealKind, state: one DealState, moneyPosts: one Int }
fact bad { some d: Deal | d.kind = LoanConverted and (d.moneyPosts != 1 or d.state != Signed) }
assert C_OBLIG_01 {
  all d: Deal | d.kind = LoanConverted implies (d.moneyPosts = 1 and d.state = Signed)
}
check C_OBLIG_01 for 3 Deal, 4 Int
