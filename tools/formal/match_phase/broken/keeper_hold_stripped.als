module match_phase_keeper_hold_stripped

abstract sig Bool {}
one sig Yes, No extends Bool {}

sig KeeperHandling {
  holding: one Bool,
  stripped: one Bool
}

// An opponent strips a keeper who is holding the ball.
fact brokenStrip {
  some k: KeeperHandling | k.holding = Yes and k.stripped = Yes
}

// C-PHASE-32
assert C_PHASE_32 {
  all k: KeeperHandling | k.holding = Yes implies k.stripped = No
}

check C_PHASE_32 for 2 KeeperHandling, 2 Bool
