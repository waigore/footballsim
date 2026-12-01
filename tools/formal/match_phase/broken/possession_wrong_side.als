module match_phase_possession_wrong_side

sig Team {}

sig Restart { team: one Team }

sig Possession {
  owner: one Team,
  origin: lone Restart
}

// C-PHASE-04
assert C_PHASE_04 {
  all p: Possession | some p.origin implies p.owner = p.origin.team
}

check C_PHASE_04 for 2 Restart, 2 Possession, 2 Team
