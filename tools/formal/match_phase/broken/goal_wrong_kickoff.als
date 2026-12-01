module match_phase_goal_wrong_kickoff

sig Team {}

sig Goal {
  scoredBy: one Team,
  concededBy: one Team,
  kickoffTeam: one Team,
  points: one Int
}

// C-PHASE-02
assert C_PHASE_02 {
  all g: Goal |
    g.scoredBy != g.concededBy and g.kickoffTeam = g.concededBy and g.points = 1
}

check C_PHASE_02 for 2 Goal, 2 Team, 8 Int
