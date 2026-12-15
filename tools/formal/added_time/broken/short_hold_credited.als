module broken_short_hold_credited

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

// A hold under 2.4 s earns a significant-restart credit.
fact brokenShortCredit {
  some h: Hold |
    h.kind = HCorner and h.half = 2 and h.boardOpen = Yes and
    h.alreadyCredited = No and h.tenths < 24 and h.credits = 1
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
