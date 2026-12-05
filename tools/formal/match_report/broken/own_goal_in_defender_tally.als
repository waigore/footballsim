module match_report_own_goal_in_defender_tally

sig Team {}

sig Goal {
  gained: one Team,
  defender: one Team,
  ownGoal: one Bool,
  penalty: one Bool
}

abstract sig Bool {}
one sig Yes, No extends Bool {}

// C-MATCH-28
assert C_MATCH_28 {
  all g: Goal |
    g.ownGoal = Yes implies
      (g.gained != g.defender and g.penalty = No)
}

check C_MATCH_28 for 2 Goal, 2 Team, 2 Bool
