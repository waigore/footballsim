module match_phase_keeper_feet_stripped

abstract sig Bool {}
one sig Yes, No extends Bool {}

sig KeeperContest {
  protected: one Bool,
  stripped: one Bool,
  touchTransferred: one Bool
}

fact brokenFeetStrip {
  some c: KeeperContest |
    c.protected = Yes and c.stripped = Yes and c.touchTransferred = Yes
}

// C-PHASE-36
assert C_PHASE_36 {
  all c: KeeperContest |
    c.protected = Yes implies (c.stripped = No and c.touchTransferred = No)
}

check C_PHASE_36 for 2 KeeperContest, 2 Bool
