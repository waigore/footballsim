module substitutions_bench_over_cap

sig Team {
  bench_named: one Int,
  named_cap: one Int
}

// C-SUB-01
assert C_SUB_01 {
  all t: Team | t.bench_named <= t.named_cap
}

check C_SUB_01 for 3 Team
