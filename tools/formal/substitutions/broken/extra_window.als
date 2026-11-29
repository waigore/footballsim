module substitutions_extra_window

sig Team {
  windows_used: one Int,
  window_limit: one Int
}

// C-SUB-03
assert C_SUB_03 {
  all t: Team | t.windows_used <= t.window_limit
}

check C_SUB_03 for 3 Team
