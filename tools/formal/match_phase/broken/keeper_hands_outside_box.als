module match_phase_keeper_hands_outside_box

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

// A keeper counts an outside-the-area handle as a save.
fact brokenArea {
  some k: KeeperHandling | k.inBox = No and k.saved = Yes
}

// C-PHASE-27
assert C_PHASE_27 {
  all k: KeeperHandling | k.saved = Yes implies k.inBox = Yes
  all k: KeeperHandling | k.inBox = No and k.saved = No implies k.indirect = No
}

check C_PHASE_27 for 2 KeeperHandling, 3 RestartKind, 2 Bool
