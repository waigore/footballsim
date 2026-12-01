module match_phase_score_drift

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

sig Score {
  home: one Int,
  away: one Int,
  goalsHome: one Int,
  goalsAway: one Int
}

sig Kick {
  countsForScore: one Bool
}

// C-PHASE-05
assert C_PHASE_05 {
  (all s: Score | s.home = s.goalsHome and s.away = s.goalsAway) and
  (all k: Kick | k.countsForScore = No)
}

check C_PHASE_05 for 2 Score, 2 Kick, 2 Team, 8 Int
