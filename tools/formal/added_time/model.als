module added_time

enum Cause { Goal, Injury, Card, Substitution, SignificantRestart, ThrowIn, Corner, FreeKick, GoalKick, Kickoff }
enum YesNo { Yes, No }

sig Credit {
  cause: one Cause,
  credited: one YesNo
}

sig Board {
  half: one Int,
  count: one Int,
  jitter: one Int,
  added: one Int
}

enum HoldKind { HThrowIn, HGoalKick, HCorner, HFreeKick, HKickoff, HPenalty }

sig Hold {
  kind: one HoldKind,
  tenths: one Int,
  half: one Int,
  boardOpen: one YesNo,
  alreadyCredited: one YesNo,
  credits: one Int
}

fun minI[a: Int, b: Int]: Int {
  a <= b implies a else b
}

fact added01 {
  all c: Credit | c.credited = Yes implies
    c.cause in Goal + Injury + Card + Substitution + SignificantRestart
}

fact added02 {
  all c: Credit | c.cause = Card implies c.credited = Yes
}

fact added03 {
  all c: Credit | c.cause = Injury implies c.credited = Yes
}

fact added04 {
  all c: Credit | c.cause = Goal implies c.credited = Yes
  all c: Credit | c.cause = Kickoff implies c.credited = No
}

fact added05 {
  all c: Credit | c.cause = Substitution implies c.credited = Yes
}

fact added06 {
  all b: Board |
    (b.half = 1 or b.half = 2) and
    (b.half = 1 implies
      (b.jitter >= 0 and b.jitter <= 50 and
       b.added = plus[20, plus[b.jitter, minI[mul[b.count, 4], 100]]])) and
    (b.half = 2 implies
      (b.jitter >= 0 and b.jitter <= 90 and
       b.added = plus[90, plus[b.jitter, minI[mul[b.count, 8], 120]]]))
}

fact added07 {
  all h: Hold |
    h.credits >= 0 and h.credits <= 1 and
    (h.credits = 1 iff
      (h.kind in HThrowIn + HGoalKick + HCorner + HFreeKick and
       (h.half = 1 or h.half = 2) and h.boardOpen = Yes and
       h.alreadyCredited = No and h.tenths >= 24))
}

fact domainBounds {
  all b: Board | b.count >= 0 and b.count <= 25
}

// C-ADDED-01
assert C_ADDED_01 {
  all c: Credit | c.credited = Yes implies
    c.cause in Goal + Injury + Card + Substitution + SignificantRestart
}

// C-ADDED-02
assert C_ADDED_02 {
  all c: Credit | c.cause = Card implies c.credited = Yes
}

// C-ADDED-03
assert C_ADDED_03 {
  all c: Credit | c.cause = Injury implies c.credited = Yes
}

// C-ADDED-04
assert C_ADDED_04 {
  (all c: Credit | c.cause = Goal implies c.credited = Yes) and
  (all c: Credit | c.cause = Kickoff implies c.credited = No)
}

// C-ADDED-05
assert C_ADDED_05 {
  all c: Credit | c.cause = Substitution implies c.credited = Yes
}

// C-ADDED-06
assert C_ADDED_06 {
  all b: Board |
    (b.half = 1 implies
      b.added = plus[20, plus[b.jitter, minI[mul[b.count, 4], 100]]]) and
    (b.half = 2 implies
      b.added = plus[90, plus[b.jitter, minI[mul[b.count, 8], 120]]])
}

// C-ADDED-07
assert C_ADDED_07 {
  all h: Hold |
    h.credits >= 0 and h.credits <= 1 and
    (h.credits = 1 iff
      (h.kind in HThrowIn + HGoalKick + HCorner + HFreeKick and
       (h.half = 1 or h.half = 2) and h.boardOpen = Yes and
       h.alreadyCredited = No and h.tenths >= 24))
}

check C_ADDED_01 for 0 Board, 3 Credit, 0 Hold, 10 Int
check C_ADDED_02 for 0 Board, 3 Credit, 0 Hold, 10 Int
check C_ADDED_03 for 0 Board, 3 Credit, 0 Hold, 10 Int
check C_ADDED_04 for 0 Board, 3 Credit, 0 Hold, 10 Int
check C_ADDED_05 for 0 Board, 3 Credit, 0 Hold, 10 Int
check C_ADDED_06 for 0 Credit, 3 Board, 0 Hold, 10 Int
check C_ADDED_07 for 0 Board, 0 Credit, 3 Hold, 10 Int

run sanity {
  some Credit
  some Board
  some Hold
  some c: Credit | c.cause = Goal and c.credited = Yes
  some b: Board | b.half = 1
  some b: Board | b.half = 2
  some h: Hold | h.credits = 1
} for 3 Credit, 3 Board, 3 Hold, 10 Int
