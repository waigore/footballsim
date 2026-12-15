module broken_already_credited_hold_double_counted

enum YesNo { Yes, No }
enum HoldKind { HThrowIn, HGoalKick, HCorner, HFreeKick, HKickoff, HPenalty }

sig Hold {
  kind: one HoldKind,
  tenths: one Int,
  half: one Int,
  boardOpen: one YesNo,
  alreadyCredited: one YesNo,
  credits: one Int
}

// An already-credited stoppage earns another significant-restart credit.
fact brokenDoubleCount {
  some h: Hold |
    h.kind = HFreeKick and h.half = 2 and h.boardOpen = Yes and
    h.alreadyCredited = Yes and h.tenths >= 24 and h.credits = 1
}

// C-ADDED-07
assert C_ADDED_07 {
  all h: Hold |
    (h.credits = 1) iff
      (h.kind in HThrowIn + HGoalKick + HCorner + HFreeKick and
       (h.half = 1 or h.half = 2) and h.boardOpen = Yes and
       h.alreadyCredited = No and h.tenths >= 24)
}

check C_ADDED_07 for 2 Hold, 10 Int
