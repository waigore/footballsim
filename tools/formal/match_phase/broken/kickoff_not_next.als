module match_phase_kickoff_not_next

sig Team {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

abstract sig Event {
  next: lone Event,
  team: one Team
}

sig Goal extends Event {
  concededBy: one Team,
  kickoffTeam: one Team,
  points: one Int
}

sig Restart extends Event {
  kind: one RestartKind
}

// C-PHASE-02
assert C_PHASE_02 {
  all g: Goal |
    (some g.next and
      (some r: Restart | r = g.next and r.kind = Kickoff and r.team = g.concededBy))
}

check C_PHASE_02 for 2 Goal, 2 Restart, 2 Team
