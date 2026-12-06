module match_phase_keeper_rehandle_save

abstract sig Bool {}
one sig Yes, No extends Bool {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

sig KeeperHandling {
  inBox: one Bool,
  lastByTeammateKick: one Bool,
  lastByTeammateThrow: one Bool,
  releasedBySelf: one Bool,
  saved: one Bool,
  restart: lone RestartKind,
  indirect: one Bool
}

// A keeper re-handles his own released ball and it counts as a save.
fact brokenRehandle {
  some k: KeeperHandling | k.inBox = Yes and k.releasedBySelf = Yes and k.saved = Yes
}

// C-PHASE-29
assert C_PHASE_29 {
  all k: KeeperHandling |
    (k.inBox = Yes and k.releasedBySelf = Yes) implies k.saved = No
}

check C_PHASE_29 for 2 KeeperHandling, 3 RestartKind, 2 Bool
