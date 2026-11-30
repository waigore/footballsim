module availability_broken_fifteen_hardcoded

// Broken variant: the per-league-length fact is removed, so the fifteen-card
// cut-off may sit at a fixed matchday instead of the league's last scheduled
// one. The model must produce a counterexample for C-AVAIL-07, or the negative
// proof is weaker than the code.

sig League {
  lastMatchday: one Int,
  cutoffFifteen: one Int
}

fact hardcoded {
  some l: League | l.lastMatchday > 0 and l.cutoffFifteen != l.lastMatchday
}

// C-AVAIL-07
assert C_AVAIL_07 { all l: League | l.cutoffFifteen = l.lastMatchday }

check C_AVAIL_07 for 2 League, 8 Int
