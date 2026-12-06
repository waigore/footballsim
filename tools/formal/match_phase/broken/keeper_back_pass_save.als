module match_phase_keeper_back_pass_save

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

// A keeper catches a teammate's deliberate kick instead of conceding the IFK.
fact brokenBan {
  some k: KeeperHandling |
    k.inBox = Yes and k.lastByTeammateKick = Yes and k.saved = Yes
}

// C-PHASE-28
assert C_PHASE_28 {
  all k: KeeperHandling |
    (k.inBox = Yes and (k.lastByTeammateKick = Yes or k.lastByTeammateThrow = Yes))
    implies k.saved = No
}

check C_PHASE_28 for 2 KeeperHandling, 3 RestartKind, 2 Bool
