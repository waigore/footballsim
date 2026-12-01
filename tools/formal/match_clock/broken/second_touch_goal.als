module match_clock_second_touch_goal

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig Completion {}
one sig None, Stopped, Out, Touch, Goal extends Completion {}

sig Penalty {
  secondTouch: one Bool,
  goalByTaker: one Bool,
  completion: one Completion
}

fact secondTouchScores {
  some k: Penalty | k.secondTouch = Yes and k.completion = Goal and k.goalByTaker = Yes
}

// C-CLOCK-04
assert C_CLOCK_04 {
  all k: Penalty | (k.secondTouch = Yes and k.completion = Goal) implies k.goalByTaker = No
}

check C_CLOCK_04 for 2 Penalty, 2 Bool
