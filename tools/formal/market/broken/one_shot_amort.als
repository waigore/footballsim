module market_broken_one_shot_amort

// Broken variant: the slice schedule fact is removed, so one season can post
// the whole fee. The model must produce a counterexample for C-AMORT-01.

sig Deal {
  fee: one Int,
  years: one Int,
  amortised: one Int,
  slices: set Slice
}

sig Slice { amount: one Int }

fact someFee { some d: Deal | d.fee > 0 and d.years > 0 }

// C-AMORT-01
assert C_AMORT_01 {
  all d: Deal | d.fee > 0 and d.years > 0 implies
    (#d.slices = d.years and d.amortised = d.fee)
}

check C_AMORT_01 for 4 but 8 Int
