module match_phase_near_post_aimed_the_other_way

abstract sig Bool {}
one sig Yes, No extends Bool {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

sig RestartSetup {
  kind: one RestartKind,
  indirect: one Bool,
  kickShot: one Bool,
  cornerNearAim: one Bool,
  aimNearFlag: one Bool,
  penaltyFromMark: one Bool
}

// A near-post corner is aimed away from the flag it was taken from.
fact brokenKick {
  some r: RestartSetup |
    r.kind = Corner and r.cornerNearAim = Yes and r.aimNearFlag = No
}

// C-PHASE-24
assert C_PHASE_24 {
  all r: RestartSetup |
    (r.kind = Corner and r.cornerNearAim = Yes implies r.aimNearFlag = Yes) and
    (r.kind = FreeKick and r.indirect = Yes implies r.kickShot = No) and
    (r.kind = Penalty implies r.penaltyFromMark = Yes)
}

check C_PHASE_24 for 2 RestartSetup, 3 RestartKind, 2 Bool
