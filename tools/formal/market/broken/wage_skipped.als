module market_broken_wage_skipped

// Broken variant: the wage ceiling fact is removed, so a signing may push the
// annual bill past the budget. The model must produce a counterexample for
// C-WAGE-01, or the negative proof is weaker than the code.

sig WageBook {
  annual: one Int,
  monthly: one Int,
  budget: one Int,
  signingAnnual: lone Int,
  replaced: one Int
}

fact someSigning { some b: WageBook | some b.signingAnnual }

// C-WAGE-01
assert C_WAGE_01 {
  all b: WageBook | some b.signingAnnual implies
    (sub[b.signingAnnual, b.replaced] <= b.budget)
}

check C_WAGE_01 for 3 WageBook, 4 Int
