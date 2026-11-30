module substitutions_sixth_change

sig Team {
  changes_made: one Int,
  change_limit: one Int
}

// C-SUB-02
assert C_SUB_02 {
  all t: Team | t.changes_made <= t.change_limit
}

check C_SUB_02 for 3 Team
