module rollover_other_cycle

sig Seed {
  index: one Int,
  label: one Int
}

abstract sig CycleRole {}
one sig Finishing, Other extends CycleRole {}

sig Cycle {
  role: one CycleRole,
  from_seed: one Seed,
  to_seed: one Seed,
  clock_from: one Int,
  clock_to: one Int
}

fact buggy_scoping {
  all c: Cycle |
    c.to_seed.index = plus[c.from_seed.index, 1] and
    c.to_seed.label = plus[c.from_seed.label, 1]
  some c: Cycle | c.role = Finishing
  some c: Cycle | c.role = Other
}

assert C_ROLL_01 {
  all c: Cycle |
    (c.role = Other implies (
      c.to_seed.index = c.from_seed.index and
      c.to_seed.label = c.from_seed.label
    )) and
    c.clock_from <= c.clock_to
}

check C_ROLL_01 for 2 Cycle, 2 Seed
