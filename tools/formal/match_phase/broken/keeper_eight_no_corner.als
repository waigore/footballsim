module match_phase_keeper_eight_no_corner

abstract sig Bool {}
one sig Yes, No extends Bool {}

sig KeeperHandling {
  handSeconds: one Int,
  cornerNearerFlag: one Bool
}

// A keeper holds past eight seconds and no corner is given.
fact brokenEight {
  some k: KeeperHandling | k.handSeconds > 8 and k.cornerNearerFlag = No
}

// C-PHASE-30
assert C_PHASE_30 {
  all k: KeeperHandling | k.handSeconds > 8 implies k.cornerNearerFlag = Yes
}

check C_PHASE_30 for 2 KeeperHandling, 2 Bool, 12 Int
