module market_broken_wage_annual_drift
sig WageBook {
  annual: one Int, monthly: one Int, budget: one Int,
  signingAnnual: lone Int, replaced: one Int
}
fact bad { some b: WageBook | b.monthly > 0 and
  (b.annual < mul[b.monthly, 12] or b.annual >= plus[mul[b.monthly, 12], 12]) }
assert C_WAGE_03 {
  all b: WageBook | b.monthly > 0 implies
    (b.annual >= mul[b.monthly, 12] and b.annual < plus[mul[b.monthly, 12], 12])
}
check C_WAGE_03 for 3 WageBook, 4 Int
