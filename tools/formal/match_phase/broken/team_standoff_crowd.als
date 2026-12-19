module match_phase_team_standoff_crowd

abstract sig Bool {}
one sig Yes, No extends Bool {}

sig RestartKind {}
one sig ThrowIn, GoalKick, Corner, FreeKick, Kickoff, Penalty extends RestartKind {}

sig TeamStandoff {
  kind: one RestartKind,
  inside: one Bool,
  pulledIn: one Bool,
  takerExempt: one Bool,
  cornerRunnerExempt: one Bool
}

// A teammate crowds the dead ball inside the 3 m standoff.
fact brokenTeamStandoff {
  some s: TeamStandoff | s.kind in ThrowIn + GoalKick + Corner + FreeKick and s.inside = Yes
}

// C-PHASE-35
assert C_PHASE_35 {
  all s: TeamStandoff |
    (s.kind in ThrowIn + GoalKick + Corner + FreeKick implies
      s.inside = No and s.pulledIn = No) and
    (s.cornerRunnerExempt = Yes implies s.kind = Corner)
}

check C_PHASE_35 for 2 TeamStandoff, 2 Bool, 7 RestartKind
