module match_clock

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

// One period of the clock: regulation's two, then extra time's two.
enum HalfIndex { First, Second, FirstET, SecondET }

abstract sig Phase {}
one sig Play, RestartP, PenaltyP, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

abstract sig Completion {}
one sig None, Stopped, Out, Touch, Goal extends Completion {}

sig Period {
  index: one HalfIndex,
  limit: one Int,
  clock: one Int,
  added: one Int,
  awardAdded: one Int,
  extended: one Bool,
  phase: one Phase
}

// A penalty owed by the period: awarded, whether it was taken, whether it is
// still pending, how it completed and whether the taker scored from his own
// second touch.
sig Penalty {
  period: one Period,
  awarded: one Bool,
  taken: one Bool,
  pending: one Bool,
  goalByTaker: one Bool,
  secondTouch: one Bool,
  completion: one Completion,
  kickoffAfter: one Bool
}

sig Event {
  kind: one EventKind,
  which: one Penalty
}

abstract sig EventKind {}
one sig Awarded, Taken extends EventKind {}

fact uniqueHalf {
  all a, b: Period | a.index = b.index implies a = b
}

// The limit is a floor: only an extension may carry the clock past it.
fact limitFloorBeforeExtension {
  all p: Period | p.extended = No implies p.clock <= p.limit
}

// An extension ends at or after the limit and never moves the posted board.
fact extensionClock {
  all p: Period | p.extended = Yes implies p.clock >= p.limit
}

fact extensionKeepsBoard {
  all p: Period | p.extended = Yes implies p.added = p.awardAdded
}

// A pending penalty holds the period open.
fact pendingHoldsPeriod {
  all p: Period, k: Penalty |
    k.period = p and k.pending = Yes implies
      p.phase not in HalfT + ETBreak + ShootoutP + FullTime
}

// Pending means awarded and not yet taken.
fact pendingDefinition {
  all k: Penalty | k.pending = Yes implies (k.awarded = Yes and k.taken = No)
}

// A penalty awarded in a period is taken before that period can end, and every
// award has its event.
fact awardedTakenBeforeEnd {
  all k: Penalty | k.awarded = Yes implies
    (all p: Period | k.period = p and p.phase in HalfT + ETBreak + ShootoutP + FullTime
      implies k.taken = Yes)
}

fact awardEvent {
  all k: Penalty | k.awarded = Yes iff (some e: Event | e.which = k and e.kind = Awarded)
}

fact takenNeedsAward {
  all k: Penalty | k.taken = Yes implies k.awarded = Yes
}

// The end-of-period kick ends on the strict Law 14 completion rule: no rebound
// follow-up goal, and a goal ends the period with no kick-off.
fact endKickCompletion {
  all k: Penalty |
    (k.completion = Stopped or k.completion = Out or k.completion = Touch) implies
      (k.taken = Yes and k.goalByTaker = No and k.kickoffAfter = No)
}

fact endKickGoal {
  all k: Penalty |
    k.completion = Goal implies (k.taken = Yes and k.kickoffAfter = No)
}

// A taker's own second touch never yields a goal.
fact secondTouchNoGoal {
  all k: Penalty | (k.secondTouch = Yes and k.completion = Goal) implies k.goalByTaker = No
}

// C-CLOCK-01
assert C_CLOCK_01 {
  (all p: Period, k: Penalty |
    k.period = p and k.pending = Yes implies
      p.phase not in HalfT + ETBreak + ShootoutP + FullTime) and
  (all k: Penalty | k.awarded = Yes implies
      (all p: Period | k.period = p and p.phase in HalfT + ETBreak + ShootoutP + FullTime
        implies k.taken = Yes))
}

// C-CLOCK-02
assert C_CLOCK_02 {
  all p: Period | p.extended = Yes implies (p.clock >= p.limit and p.added = p.awardAdded)
}

// C-CLOCK-03
assert C_CLOCK_03 {
  all k: Penalty |
    (k.completion = Stopped or k.completion = Out or k.completion = Touch) implies
      (k.taken = Yes and k.goalByTaker = No and k.kickoffAfter = No)
    and
    (k.completion = Goal implies (k.taken = Yes and k.kickoffAfter = No))
}

// C-CLOCK-04
assert C_CLOCK_04 {
  all k: Penalty | (k.secondTouch = Yes and k.completion = Goal) implies k.goalByTaker = No
}

check C_CLOCK_01 for 4 Period, 3 Penalty, 3 Event, 6 Int, 2 Bool
check C_CLOCK_02 for 4 Period, 3 Penalty, 3 Event, 6 Int, 2 Bool
check C_CLOCK_03 for 4 Period, 3 Penalty, 3 Event, 6 Int, 2 Bool
check C_CLOCK_04 for 4 Period, 3 Penalty, 3 Event, 6 Int, 2 Bool

run sanity {
  some Period
  some k: Penalty | k.pending = Yes
  some p: Period | p.extended = Yes
  some k: Penalty | k.completion = Goal
} for 4 Period, 3 Penalty, 3 Event, 6 Int, 2 Bool
