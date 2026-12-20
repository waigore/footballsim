module substitutions_broken_stale_stoppage_token

sig Team {
  stale_stoppage_tokens: one Int
}

// C-SUB-03
assert C_SUB_03 {
  all t: Team | t.stale_stoppage_tokens = 0
}

check C_SUB_03 for 3 Team
