module match_clock_kickoff_after_goal

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Completion {}
one sig None, Stopped, Out, Touch, Goal extends Completion {}

sig Penalty {
  taken: one Bool,
  goalByTaker: one Bool,
  completion: one Completion,
  kickoffAfter: one Bool
}

fact kickoffFollows {
  some k: Penalty | k.taken = Yes and k.completion = Goal and k.kickoffAfter = Yes
}

// C-CLOCK-03
assert C_CLOCK_03 {
  all k: Penalty | (k.completion = Goal implies (k.taken = Yes and k.kickoffAfter = No))
}

check C_CLOCK_03 for 2 Penalty, 2 Bool
