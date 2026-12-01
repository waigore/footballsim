module market_broken_wage_override_silent
sig WageBook {
  annual: one Int, monthly: one Int, budget: one Int,
  signingAnnual: lone Int, replaced: one Int
}
sig OverrideStamp { book: one WageBook }
fact someOver { some OverrideStamp }
assert C_WAGE_02 {
  all o: OverrideStamp | sub[o.book.signingAnnual, o.book.replaced] > o.book.budget
}
check C_WAGE_02 for 3 WageBook, 3 OverrideStamp, 4 Int
