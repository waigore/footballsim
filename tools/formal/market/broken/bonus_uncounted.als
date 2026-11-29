module market_broken_bonus_uncounted

// Broken variant: the projected commit cost fact is removed, so the signing
// bonus can fall outside the projection. The model must produce a
// counterexample for C-FFP-02.

sig Deal {
  amort: one Int,
  wage: one Int,
  agent: one Int,
  bonus: one Int,
  solidarity: one Int,
  training: one Int,
  projected: one Int
}

fact someBonus { some d: Deal | d.bonus > 0 }

// C-FFP-02
assert C_FFP_02 {
  all d: Deal |
    d.projected = plus[d.amort, plus[mul[d.wage, 52],
      plus[d.agent, plus[d.bonus, plus[d.solidarity, d.training]]]]]
}

check C_FFP_02 for 3 but 8 Int
