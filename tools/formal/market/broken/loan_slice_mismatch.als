module market_broken_loan_slice_mismatch
enum DealKind { Permanent, Loan, LoanConverted }
sig Slice {}
sig Deal { kind: one DealKind, fee: one Int, years: one Int, amortised: one Int, slices: set Slice }
fact bad { some d: Deal | d.kind = LoanConverted and (d.amortised != d.fee or #d.slices != d.years) }
assert C_LOAN_02 {
  all d: Deal | d.kind = LoanConverted implies (d.amortised = d.fee and #d.slices = d.years)
}
check C_LOAN_02 for 3 Deal, 4 Slice, 4 Int
