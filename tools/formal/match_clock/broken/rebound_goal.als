module match_clock_rebound_goal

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

fact reboundFollowUp {
  some k: Penalty |
    k.taken = Yes and k.completion = Touch and k.goalByTaker = Yes
}

// C-CLOCK-03
assert C_CLOCK_03 {
  all k: Penalty |
    (k.completion = Touch) implies (k.taken = Yes and k.goalByTaker = No and k.kickoffAfter = No)
}

check C_CLOCK_03 for 2 Penalty, 2 Bool
