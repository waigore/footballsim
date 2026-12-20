module substitutions_broken_oversized_batch

sig Team {
  ordinary_batch_changes: one Int
}

// C-SUB-14
assert C_SUB_14 {
  all t: Team | t.ordinary_batch_changes <= 3
}

check C_SUB_14 for 3 Team
