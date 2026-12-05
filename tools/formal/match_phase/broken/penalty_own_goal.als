module match_phase_penalty_own_goal

sig Team {}

sig Man { side: one Team }

sig Goal {
  gained: one Team,
  concededBy: one Team,
  ownGoal: one Bool,
  penalty: one Bool,
  scorer: one Man,
  helper: lone Man
}

abstract sig Bool {}
one sig Yes, No extends Bool {}

// C-PHASE-15
assert C_PHASE_15 {
  all g: Goal |
    g.penalty = Yes implies
      (g.ownGoal = No and g.scorer.side = g.gained and no g.helper)
}

check C_PHASE_15 for 2 Goal, 2 Team, 2 Man, 2 Bool
