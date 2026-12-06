module match_phase_foul_free_kick_waited_1s

abstract sig Bool {}
one sig Yes, No extends Bool {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

sig RestartSetup {
  kind: one RestartKind,
  waitSeconds: one Int,
  baseWait: one Int,
  callerShort: one Bool
}

// The foul path replaces the free kick's own wait.
fact brokenWait {
  some r: RestartSetup |
    r.kind = FreeKick and r.waitSeconds = 1 and r.baseWait = 2
}

// C-PHASE-25
assert C_PHASE_25 {
  all r: RestartSetup |
    r.waitSeconds = r.baseWait and r.callerShort = No
}

check C_PHASE_25 for 2 RestartSetup, 3 RestartKind, 2 Bool, 4 Int
