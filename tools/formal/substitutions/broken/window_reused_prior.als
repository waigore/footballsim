module substitutions_broken_window_reused_prior

sig Team {
  reused_prior_windows: one Int
}

// C-SUB-03
assert C_SUB_03 {
  all t: Team | t.reused_prior_windows = 0
}

check C_SUB_03 for 3 Team
