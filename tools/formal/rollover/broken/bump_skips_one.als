module rollover_bump_skips_one

sig Seed {
  index: one Int,
  label: one Int
}

sig Bump {
  from: one Seed,
  to: one Seed
}

// C-ROLL-01
assert C_ROLL_01 {
  all b: Bump |
    b.to.index = plus[b.from.index, 1] and b.to.label = plus[b.from.label, 1]
}

check C_ROLL_01 for 2 Seed, 1 Bump
