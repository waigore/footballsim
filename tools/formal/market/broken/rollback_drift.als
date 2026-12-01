module market_broken_rollback_drift
sig Rollback { preTotal: one Int, postTotal: one Int }
fact drift { some b: Rollback | b.preTotal != b.postTotal }
assert C_MONEY_03 { all b: Rollback | b.preTotal = b.postTotal }
check C_MONEY_03 for 3 Rollback, 4 Int
