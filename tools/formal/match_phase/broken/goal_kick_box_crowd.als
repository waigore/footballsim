module match_phase_goal_kick_box_crowd

abstract sig Bool {}
one sig Yes, No extends Bool {}

sig GoalKickBox {
  inside: one Bool,
  pulledIn: one Bool
}

// A goal kick lets an opponent stand inside the penalty area.
fact brokenGoalKickBox {
  some b: GoalKickBox | b.inside = Yes
}

// C-PHASE-34
assert C_PHASE_34 {
  all b: GoalKickBox | b.inside = No and b.pulledIn = No
}

check C_PHASE_34 for 2 GoalKickBox, 2 Bool
