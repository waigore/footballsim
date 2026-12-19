module match_phase_out_end_swap

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

abstract sig GoalEnd {}
one sig LeftGoal, RightGoal extends GoalEnd {}

enum HalfIndex { First, Second, FirstET, SecondET }

sig Half {
  index: one HalfIndex,
  inExtraTime: one Bool
}

sig BallExit {
  ownEnd: one GoalEnd,
  crossedEnd: one GoalEnd,
  lockEnd: one GoalEnd,
  spotEnd: one GoalEnd,
  crossOnLine: one Bool,
  snapped: one Bool,
  ownEndFirst: one GoalEnd,
  ownEndSecond: one GoalEnd,
  half: one Half
}

// C-PHASE-38
// The lock may snap to the opposite end after the half-time swap, so the
// locked line need not equal the crossed line or the defending side's own end.
assert C_PHASE_38 {
  all x: BallExit |
    x.lockEnd = x.crossedEnd and x.lockEnd = x.ownEnd and
    x.crossOnLine = Yes and x.spotEnd = x.crossedEnd and x.snapped = No and
    x.ownEndFirst != x.ownEndSecond and
    (x.half.index in First + FirstET implies x.ownEnd = x.ownEndFirst) and
    (x.half.index in Second + SecondET implies x.ownEnd = x.ownEndSecond)
}

check C_PHASE_38 for 1 BallExit, 2 GoalEnd, 4 Half, 2 Team
