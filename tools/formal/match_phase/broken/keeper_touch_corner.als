module match_phase_keeper_touch_corner

sig Team {}

sig Man { side: one Team }

sig Goal {
  gained: one Team,
  concededBy: one Team,
  ownGoal: one Bool,
  lastTouchTeam: one Team,
  lastTouchKeeper: one Bool,
  scorer: one Man
}

abstract sig Bool {}
one sig Yes, No extends Bool {}

// C-PHASE-14
assert C_PHASE_14 {
  all g: Goal |
    (g.ownGoal = Yes implies
      (g.lastTouchTeam = g.concededBy and g.scorer.side = g.concededBy)) and
    (g.ownGoal = No implies
      (g.lastTouchTeam = g.gained and g.scorer.side = g.gained))
}

check C_PHASE_14 for 2 Goal, 2 Team, 2 Man, 2 Bool
