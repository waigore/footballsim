module match_phase

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

abstract sig Phase {}
one sig Play, RestartP, GoalP, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

abstract sig Cause {}
one sig GoalCause, BallOut, Foul, PeriodStart extends Cause {}

sig Transition {
  from: one Phase,
  to: one Phase
}

sig Goal {
  scoredBy: one Team,
  concededBy: one Team,
  kickoffTeam: one Team,
  points: one Int
}

sig Gate {
  from: one Phase,
  to: one Phase,
  level: one Bool,
  allowed: one Bool,
  requiresWinner: one Bool
}

sig Restart {
  cause: one Cause,
  kind: one RestartKind,
  team: one Team,
  entitled: one Team
}

sig Score {
  home: one Int,
  away: one Int,
  goalsHome: one Int,
  goalsAway: one Int
}

sig Kick {
  countsForScore: one Bool
}

sig SentOff {
  returned: one Bool
}

sig Offside {
  inOppHalf: one Bool,
  nearerThanBall: one Bool,
  nearerThanSecondLast: one Bool,
  position: one Bool,
  involved: one Bool,
  offence: one Bool,
  deliberatePlay: one Bool,
  deflected: one Bool,
  saved: one Bool,
  restartKind: one RestartKind,
  whistles: one Int
}

fact legalTransitions {
  all t: Transition |
    (t.from = Play implies
      t.to in RestartP + GoalP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = RestartP implies
      t.to in Play + RestartP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = GoalP implies t.to = RestartP) and
    (t.from = HalfT implies t.to = RestartP) and
    (t.from = ETBreak implies t.to = RestartP) and
    (t.from = ShootoutP implies t.to = FullTime)
}

fact goalKickoff {
  all g: Goal |
    g.scoredBy != g.concededBy and g.kickoffTeam = g.concededBy and g.points = 1
}

fact clockGates {
  all g: Gate |
    (g.to = ETBreak implies
      (g.level = Yes and g.allowed = Yes and g.requiresWinner = Yes)) and
    (g.to = ShootoutP implies (g.level = Yes and g.requiresWinner = Yes)) and
    (g.to = HalfT implies g.from = Play)
}

fact restartCause {
  all r: Restart |
    (r.cause = GoalCause implies r.kind = Kickoff) and
    (r.cause = BallOut implies r.kind in ThrowIn + Corner + GoalKick) and
    (r.cause = Foul implies r.kind in FreeKick + Penalty) and
    (r.cause = PeriodStart implies r.kind = Kickoff) and
    r.team = r.entitled
}

fact scoreFromGoals {
  all s: Score | s.home = s.goalsHome and s.away = s.goalsAway
}

fact shootoutKicksDoNotScore {
  all k: Kick | k.countsForScore = No
}

fact sentOffStaysOff {
  all s: SentOff | s.returned = No
}

fact offsidePosition {
  all o: Offside |
    o.position = Yes implies
      (o.inOppHalf = Yes and o.nearerThanBall = Yes and o.nearerThanSecondLast = Yes)
}

fact offsideInvolvement {
  all o: Offside |
    o.offence = Yes implies (o.position = Yes and o.involved = Yes)
}

fact offsideReset {
  all o: Offside |
    (o.deliberatePlay = Yes implies o.offence = No) and
    ((o.deflected = Yes or o.saved = Yes) implies o.position = Yes)
}

fact offsideRestartExempt {
  all o: Offside |
    (o.restartKind = GoalKick or o.restartKind = ThrowIn or o.restartKind = Corner)
    implies o.offence = No
}

fact oneWhistle {
  all o: Offside | o.whistles = 1
}

// C-PHASE-01
assert C_PHASE_01 {
  all t: Transition |
    (t.from = Play implies
      t.to in RestartP + GoalP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = RestartP implies
      t.to in Play + RestartP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = GoalP implies t.to = RestartP) and
    (t.from = HalfT implies t.to = RestartP) and
    (t.from = ETBreak implies t.to = RestartP) and
    (t.from = ShootoutP implies t.to = FullTime)
}

// C-PHASE-02
assert C_PHASE_02 {
  all g: Goal |
    g.scoredBy != g.concededBy and g.kickoffTeam = g.concededBy and g.points = 1
}

// C-PHASE-03
assert C_PHASE_03 {
  all g: Gate |
    (g.to = ETBreak implies
      (g.level = Yes and g.allowed = Yes and g.requiresWinner = Yes)) and
    (g.to = ShootoutP implies (g.level = Yes and g.requiresWinner = Yes)) and
    (g.to = HalfT implies g.from = Play)
}

// C-PHASE-04
assert C_PHASE_04 {
  all r: Restart |
    (r.cause = GoalCause implies r.kind = Kickoff) and
    (r.cause = BallOut implies r.kind in ThrowIn + Corner + GoalKick) and
    (r.cause = Foul implies r.kind in FreeKick + Penalty) and
    (r.cause = PeriodStart implies r.kind = Kickoff) and
    r.team = r.entitled
}

// C-PHASE-05
assert C_PHASE_05 {
  (all s: Score | s.home = s.goalsHome and s.away = s.goalsAway) and
  (all k: Kick | k.countsForScore = No)
}

// C-PHASE-06
assert C_PHASE_06 { all s: SentOff | s.returned = No }

// C-PHASE-07
assert C_PHASE_07 {
  all o: Offside |
    o.position = Yes implies
      (o.inOppHalf = Yes and o.nearerThanBall = Yes and o.nearerThanSecondLast = Yes)
}

// C-PHASE-08
assert C_PHASE_08 {
  all o: Offside | o.offence = Yes implies (o.position = Yes and o.involved = Yes)
}

// C-PHASE-09
assert C_PHASE_09 {
  all o: Offside |
    (o.deliberatePlay = Yes implies o.offence = No) and
    ((o.deflected = Yes or o.saved = Yes) implies o.position = Yes)
}

// C-PHASE-10
assert C_PHASE_10 {
  all o: Offside |
    (o.restartKind = GoalKick or o.restartKind = ThrowIn or o.restartKind = Corner)
    implies o.offence = No
}

// C-PHASE-11
assert C_PHASE_11 { all o: Offside | o.whistles = 1 }

check C_PHASE_01 for 2 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 3 Team, 8 Int
check C_PHASE_02 for 1 Transition, 2 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 3 Team, 8 Int
check C_PHASE_03 for 1 Transition, 1 Goal, 2 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 3 Team, 8 Int
check C_PHASE_04 for 1 Transition, 1 Goal, 1 Gate, 2 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 3 Team, 8 Int
check C_PHASE_05 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 2 Score, 2 Kick, 1 SentOff, 1 Offside, 3 Team, 8 Int
check C_PHASE_06 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 2 SentOff, 1 Offside, 3 Team, 8 Int
check C_PHASE_07 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 3 Team, 8 Int
check C_PHASE_08 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 3 Team, 8 Int
check C_PHASE_09 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 3 Team, 8 Int
check C_PHASE_10 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 3 Team, 8 Int
check C_PHASE_11 for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 3 Team, 8 Int

run sanity { some Offside } for 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 3 Team, 8 Int
