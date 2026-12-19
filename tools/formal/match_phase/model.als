module match_phase

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

sig Man { side: one Team }

abstract sig Phase {}
one sig Play, RestartP, GoalP, HalfT, ETBreak, ShootoutP, FullTime extends Phase {}

abstract sig RestartKind {}
one sig Kickoff, ThrowIn, Corner, GoalKick, FreeKick, Penalty extends RestartKind {}

abstract sig Cause {}
one sig GoalCause, BallOut, Foul, PeriodStart extends Cause {}

// One period of the clock: regulation's two, then extra time's two. The index
// lets half-time, the extra-time break and the shootout gate name the half
// they close or open.
enum HalfIndex { First, Second, FirstET, SecondET }

sig Half {
  index: one HalfIndex,
  inExtraTime: one Bool
}

sig Transition {
  from: one Phase,
  to: one Phase
}

sig Gate {
  from: one Phase,
  to: one Phase,
  level: one Bool,
  allowed: one Bool,
  requiresWinner: one Bool,
  closes: lone Half
}

// The match log. Every goal, restart, shootout kick and sending-off is one row
// of one chain, so "the event after a goal" has exactly one answer.
abstract sig Event {
  next: lone Event,
  half: one Half,
  team: one Team
}

sig Goal extends Event {
  concededBy: one Team,
  kickoffTeam: one Team,
  points: one Int,
  endPeriod: one Bool,
  ownGoal: one Bool,
  penalty: one Bool,
  lastTouchTeam: one Team,
  lastTouchKeeper: one Bool,
  lastTouchFair: one Bool,
  scorer: one Man,
  helper: lone Man,
  helperAge: one Int,
  taker: lone Man
}

sig Restart extends Event {
  cause: one Cause,
  kind: one RestartKind,
  entitled: one Team
}

sig Kick extends Event {
  countsForScore: one Bool
}

sig SentOff extends Event {
  returned: one Bool
}

sig Score {
  home: one Int,
  away: one Int,
  goalsHome: one Int,
  goalsAway: one Int
}

// Who has the ball: the side, whether it is loose, and the logged event that
// gave it away or won it. A row with no `origin` is possession the match opened
// with.
sig Possession {
  owner: one Team,
  loose: one Bool,
  origin: lone Event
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

// One tick's liveness and the result written when the floor of seven breaks.
// Scores are the full side's; `shortOnly` names the offender (one side short,
// not both). A void is 0-0; a forfeit is 3-0 unless the full side already led
// by more than three, when the live score stands.
sig Outcome {
  onPitch: one Int,
  abandoned: one Bool,
  shortOnly: one Bool,
  liveFor: one Int,
  liveAgainst: one Int,
  finalFor: one Int,
  finalAgainst: one Int
}

// A throw-in restart and its stand-off. `inside` means some opponent stands
// within 2 m of the spot; `pulledIn` means the stand-off moved an opponent who
// was already outside the ring closer to it.
sig ThrowInStandoff {
  inside: one Bool,
  pulledIn: one Bool
}

// A goal kick and its penalty-area hold. `inside` means an opponent stands in
// the kicking side's area; `pulledIn` means the hold moved an opponent who was
// already outside it closer to the area.
sig GoalKickBox {
  inside: one Bool,
  pulledIn: one Bool
}

// The restart side's own teammates during a dead ball. `inside` means a
// non-taker teammate stands within 3 m of the spot; `pulledIn` means the
// standoff moved a teammate who was already outside the ring closer to it.
// `kind` names the restart; `takerExempt` and `cornerRunnerExempt` record the
// two exemptions.
sig TeamStandoff {
  kind: one RestartKind,
  inside: one Bool,
  pulledIn: one Bool,
  takerExempt: one Bool,
  cornerRunnerExempt: one Bool
}

// One dead-ball restart's taker, ring, kick, wait and hold. `insideOpponents`
// counts opponents inside the ring; `goalLineExempt` counts the free-kick
// exception standing between the posts; `aimNearFlag` says a corner is aimed
// toward the flag it was taken from. The hold row records the lead / deficit
// multiplier and whether the late window is open.
sig RestartSetup {
  kind: one RestartKind,
  takerOutfield: one Bool,
  takerKeeper: one Bool,
  nearestOutfield: one Bool,
  shirtLowest: one Bool,
  insideOpponents: one Int,
  goalLineExempt: one Int,
  pulledIn: one Bool,
  kickShot: one Bool,
  indirect: one Bool,
  cornerNearAim: one Bool,
  cornerFarAim: one Bool,
  aimNearFlag: one Bool,
  penaltyFromMark: one Bool,
  waitSeconds: one Int,
  baseWait: one Int,
  callerShort: one Bool,
  holdLead: one Bool,
  holdTrailing: one Bool,
  holdValue: one Int,
  holdBase: one Int,
  late: one Bool
}

fact populated {
  some Half
  some Possession
  some Event
}

fact legalTransitions {
  all t: Transition |
    (t.from = Play implies
      t.to in RestartP + GoalP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = RestartP implies
      t.to in Play + RestartP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = GoalP implies t.to in RestartP + HalfT + ETBreak + FullTime) and
    (t.from = HalfT implies t.to = RestartP) and
    (t.from = ETBreak implies t.to = RestartP) and
    (t.from = ShootoutP implies t.to = FullTime)
}

fact halfIndex {
  all h: Half | (h.inExtraTime = Yes) iff (h.index in FirstET + SecondET)
  all a, b: Half | a.index = b.index implies a = b
}

fact halfGates {
  all g: Gate |
    (g.to = HalfT implies (some g.closes and g.closes.index = First)) and
    (g.to = ETBreak implies (some g.closes and g.closes.index in Second + FirstET)) and
    (g.to = ShootoutP implies (some g.closes and g.closes.index in Second + SecondET))
}

fact shootoutHalf {
  all k: Kick | k.half.index in Second + SecondET
}

fact eventChain {
  some Event
  one Event - Event.next
  no e: Event | e in e.^next
  all e: Event | lone e.~next
  let head = Event - Event.next | Event = head.*next
}

fact goalThenKickoff {
  all g: Goal | g.endPeriod = No implies
    (some g.next and
      (some r: Restart | r = g.next and r.kind = Kickoff and r.team = g.concededBy))
}

fact endPeriodGoalNoKickoff {
  all g: Goal | g.endPeriod = Yes implies
    (no g.next or (some r: Restart | r = g.next and r.kind != Kickoff))
}

fact goalScoresOnce {
  all g: Goal |
    g.team != g.concededBy and g.kickoffTeam = g.concededBy and g.points = 1
}

// The last fair touch decides: an own goal is exactly a goal whose last fair
// touch is a defending player (the keeper included), and the helper is the
// scoring side's last touch inside the sixteen-second window, never the scorer.
fact goalCredit {
  all g: Goal |
    (g.ownGoal = Yes implies
      (g.lastTouchFair = Yes and
       g.lastTouchTeam = g.concededBy and g.scorer.side = g.concededBy)) and
    (g.ownGoal = No implies
      (g.lastTouchTeam = g.team and g.scorer.side = g.team)) and
    (some g.helper implies
      (g.helper.side = g.team and g.helper != g.scorer and
       g.helperAge >= 0 and g.helperAge < 16))
}

// A goal marked a penalty is always the taker's, never an own goal, and carries
// no helper.
fact penaltyGoal {
  all g: Goal |
    g.penalty = Yes implies
      (g.ownGoal = No and g.scorer.side = g.team and no g.helper and
       (some g.taker implies g.taker.side = g.team))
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

fact scoreFromEvents {
  all s: Score | plus[s.home, s.away] = #Goal
}

fact shootoutKicksDoNotScore {
  all k: Kick | k.countsForScore = No
}

fact sentOffStaysOff {
  all s: SentOff | s.returned = No
}

fact possessionFollowsEvent {
  all p: Possession | some p.origin implies
    ((p.origin in Goal) implies
      (some g: Goal | g = p.origin and p.owner = g.concededBy)) and
    ((p.origin in Restart) implies
      (some r: Restart | r = p.origin and p.owner = r.team)) and
    (not (p.origin in Goal + Restart) implies p.owner = p.origin.team)
}

fact looseKeepsSide {
  all p: Possession | p.loose = Yes implies
    (some p.origin and p.owner = p.origin.team)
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

fact abandonTick {
  all x: Outcome | x.onPitch < 7 implies x.abandoned = Yes
}

fact abandonAward {
  all x: Outcome | x.abandoned = Yes implies
    ((x.shortOnly = No) implies
      (x.finalFor = 0 and x.finalAgainst = 0)) and
    ((x.shortOnly = Yes) implies
      ((x.liveFor - x.liveAgainst > 3) implies
        (x.finalFor = x.liveFor and x.finalAgainst = x.liveAgainst)) and
      ((x.liveFor - x.liveAgainst <= 3) implies
        (x.finalFor = 3 and x.finalAgainst = 0)))
}

fact throwInStandoff {
  all t: ThrowInStandoff | t.inside = No and t.pulledIn = No
}

fact goalKickBox {
  all b: GoalKickBox | b.inside = No and b.pulledIn = No
}

fact teamStandoff {
  all s: TeamStandoff |
    s.inside = No and s.pulledIn = No and
    (s.cornerRunnerExempt = Yes implies s.kind = Corner)
}

fact restartTaker {
  all r: RestartSetup |
    (r.kind in ThrowIn + Corner + FreeKick implies
      (r.takerOutfield = Yes and r.takerKeeper = No and
       r.nearestOutfield = Yes and r.shirtLowest = Yes)) and
    (r.kind = GoalKick implies (r.takerKeeper = Yes and r.takerOutfield = No)) and
    (r.kind = Penalty implies (r.takerOutfield = Yes and r.takerKeeper = No))
}

fact restartRing {
  all r: RestartSetup |
    r.pulledIn = No and r.insideOpponents >= 0 and r.goalLineExempt >= 0 and
    (r.kind = Corner implies (r.insideOpponents = 0 and r.goalLineExempt = 0)) and
    (r.kind = FreeKick implies r.insideOpponents <= r.goalLineExempt) and
    (r.kind not in Corner + FreeKick implies r.insideOpponents = 0)
}

fact restartKick {
  all r: RestartSetup |
    (r.kind = Corner implies
      ((r.cornerNearAim = Yes) iff (r.aimNearFlag = Yes)) and
      ((r.cornerFarAim = Yes) iff (r.aimNearFlag = No))) and
    (r.kind = FreeKick and r.indirect = Yes implies r.kickShot = No) and
    (r.kind = Penalty implies (r.penaltyFromMark = Yes and r.kickShot = Yes))
}

fact restartWait {
  all r: RestartSetup | r.waitSeconds = r.baseWait and r.callerShort = No
}

fact restartHold {
  all r: RestartSetup |
    (r.kind in Kickoff + Penalty implies r.holdValue = 0) and
    (r.holdLead = Yes implies r.holdValue >= r.holdBase) and
    (r.holdTrailing = Yes implies r.holdValue <= r.holdBase) and
    (r.holdValue != r.holdBase implies r.late = Yes)
}


abstract sig OutLine {}
one sig TouchLine, GoalLine extends OutLine {}

abstract sig GoalEnd {}
one sig LeftGoal, RightGoal extends GoalEnd {}

abstract sig ShotBranch {}
one sig Planned, Save, Frame, Miss, Loose extends ShotBranch {}

abstract sig FrameBand {}
one sig NoBand, PostBand, BarBand extends FrameBand {}

abstract sig Verdict {}
one sig GoalMouth, Post, Bar, Out extends Verdict {}

// One ball out of play. `line` is the boundary the point crossed; `defender`
// is the side defending that goal line; `kind` and `entitled` are locked at the
// crossing. `spotLine`, `spotOnCrossedLine`, `flagHalf`, `spotAlong` and
// `spotInsetM` carry the restart spot: on the crossed line, on the crossing's
// half of the width, along the crossing length, or inset from the crossed goal
// line by the goal kick's 5.5 m.
sig BallExit {
  line: one OutLine,
  defender: one Team,
  lastTouch: lone Team,
  possession: lone Team,
  loose: one Bool,
  away: one Team,
  kind: one RestartKind,
  entitled: one Team,
  spotLine: one OutLine,
  spotOnCrossedLine: one Bool,
  flagHalf: one Bool,
  spotAlong: one Bool,
  spotInsetM: one Int,
  ownEnd: one GoalEnd,
  crossedEnd: one GoalEnd,
  lockEnd: one GoalEnd,
  spotEnd: one GoalEnd,
  crossOnLine: one Bool,
  snapped: one Bool,
  ownEndFirst: one GoalEnd,
  ownEndSecond: one GoalEnd,
  half: one Half
}

sig GoalLineCross {
  branch: one ShotBranch,
  plannedGoal: one Bool,
  band: one FrameBand,
  mouth: one Bool,
  lastTouchAttacking: one Bool,
  verdict: one Verdict,
  credited: one Bool,
  reboundInside: one Bool,
  inwardVelocity: one Bool,
  shotCleared: one Bool,
  preLockedOut: one Bool,
  resolvedAsWoodwork: one Bool
}

fact outKind {
  all x: BallExit |
    x.away != x.defender and x.entitled in x.defender + x.away and
    (x.line = GoalLine implies
      (x.kind in Corner + GoalKick and
       (x.kind = Corner iff x.lastTouch = x.defender) and
       (x.kind = Corner implies x.entitled != x.defender) and
       (x.kind = GoalKick implies x.entitled = x.defender))) and
    (x.line = TouchLine implies
      (x.kind = ThrowIn and
       ((some x.lastTouch) implies x.entitled != x.lastTouch) and
       ((no x.lastTouch and x.loose = No and some x.possession) implies
          x.entitled != x.possession) and
       ((no x.lastTouch and (x.loose = Yes or no x.possession)) implies
          x.entitled = x.away)))
}

fact outSpot {
  all x: BallExit |
    x.spotLine = x.line and x.spotOnCrossedLine = Yes and
    (x.kind = Corner implies (x.flagHalf = Yes and x.spotInsetM = 0)) and
    (x.kind = GoalKick implies x.spotInsetM >= 5) and
    (x.kind = ThrowIn implies (x.spotAlong = Yes and x.spotInsetM = 0))
}

fact outEndLock {
  all x: BallExit |
    x.lockEnd = x.crossedEnd and x.lockEnd = x.ownEnd and
    x.crossOnLine = Yes and x.spotEnd = x.crossedEnd and x.snapped = No and
    x.ownEndFirst != x.ownEndSecond and
    (x.half.index in First + FirstET implies x.ownEnd = x.ownEndFirst) and
    (x.half.index in Second + SecondET implies x.ownEnd = x.ownEndSecond)
}

fact goalLineVerdict {
  all c: GoalLineCross |
    (c.plannedGoal = Yes iff c.branch = Planned) and
    (c.verdict = GoalMouth iff (c.mouth = Yes and c.branch not in Miss + Frame)) and
    (c.verdict = Post iff (c.band = PostBand and c.branch not in Miss + Planned)) and
    (c.verdict = Bar iff (c.band = BarBand and c.branch not in Miss + Planned)) and
    (c.verdict = Out iff (not (c.mouth = Yes and c.branch not in Miss + Frame) and
      not (c.band = PostBand and c.branch not in Miss + Planned) and
      not (c.band = BarBand and c.branch not in Miss + Planned)))
}

fact goalLineWoodwork {
  all c: GoalLineCross |
    (c.verdict in Post + Bar implies
      (c.resolvedAsWoodwork = c.lastTouchAttacking and
       c.preLockedOut = No and
       (c.lastTouchAttacking = Yes implies
         (c.credited = Yes and c.reboundInside = Yes and
          c.inwardVelocity = Yes and c.shotCleared = Yes)) and
       (c.lastTouchAttacking = No implies c.credited = No)))
}

// One keeper hand claim and the sanctions around it. `inBox` is his own penalty
// area; `lastByTeammateKick`, `lastByTeammateThrow` and `releasedBySelf` are the
// three bans inside the box; `saved` marks a legal hold or parry; `restart`
// names the whistle's restart (`none` for a legal catch) and `indirect` its
// kind. `handSeconds` is the time in hand control; `cornerNearerFlag` says the
// eight-second corner went to the flag nearer where he stood. `attemptedIllegal`
// says the AI's own decision path tried a claim the law forbids. `holding` with
// `stripped` says an opponent took a held ball off him. The short kick's four
// gates are `possession`, `pressure`, `rollPassed` and `mateNear`.
sig KeeperHandling {
  inBox: one Bool,
  lastByTeammateKick: one Bool,
  lastByTeammateThrow: one Bool,
  releasedBySelf: one Bool,
  saved: one Bool,
  restart: lone RestartKind,
  indirect: one Bool,
  handSeconds: one Int,
  cornerNearerFlag: one Bool,
  attemptedIllegal: one Bool,
  holding: one Bool,
  stripped: one Bool,
  shortKick: one Bool,
  shortPossession: one Bool,
  shortPressure: one Bool,
  rollPassed: one Bool,
  mateNear: one Bool
}

// One contest on a keeper's possession. `holding` is a legal hand hold;
// `protected` is the two-second feet-possession window inside his own area;
// `stripped` says an opponent took the ball; `touchTransferred` says the
// illegal contest changed the last touch used for goal crediting.
sig KeeperContest {
  inOwnBox: one Bool,
  holding: one Bool,
  protected: one Bool,
  stripped: one Bool,
  touchTransferred: one Bool
}

// A held ball and the protected feet window are never stripped, and an illegal
// contest never transfers the last touch for goal crediting.
fact keeperContest {
  all c: KeeperContest |
    (c.protected = Yes implies c.inOwnBox = Yes) and
    ((c.holding = Yes or c.protected = Yes) implies
      (c.stripped = No and c.touchTransferred = No))
}

// The bans and the area bound. A legal catch (a save) only happens inside his
// own area, never on a teammate's deliberate kick or direct throw-in, and never
// after his own release. Each of those, and a handle outside the area, is a
// free kick to the other side - an indirect one for the in-area bans and a
// direct one outside the area - never a save.
fact keeperHands {
  all k: KeeperHandling |
    (k.saved = Yes implies
      (k.inBox = Yes and k.lastByTeammateKick = No and
       k.lastByTeammateThrow = No and k.releasedBySelf = No and no k.restart)) and
    (k.inBox = No and k.saved = No implies k.indirect = No) and
    ((k.lastByTeammateKick = Yes or k.lastByTeammateThrow = Yes or
      k.releasedBySelf = Yes) and k.inBox = Yes and k.saved = No implies
      (some k.restart and k.restart = FreeKick and k.indirect = Yes))
}

// The eight-second corner goes to the flag nearer where he stood.
fact keeperEight {
  all k: KeeperHandling |
    (k.handSeconds > 8 implies k.cornerNearerFlag = Yes)
}

// The AI never elects an illegal claim and never strips a held ball.
fact keeperAvoid {
  all k: KeeperHandling |
    k.attemptedIllegal = No and (k.holding = Yes implies k.stripped = No)
}

// A short kick from his hands only behind all four gates.
fact keeperShortKick {
  all k: KeeperHandling |
    k.shortKick = Yes implies
      (k.shortPossession = Yes and k.shortPressure = Yes and
       k.rollPassed = Yes and k.mateNear = Yes)
}

// C-PHASE-01
assert C_PHASE_01 {
  all t: Transition |
    (t.from = Play implies
      t.to in RestartP + GoalP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = RestartP implies
      t.to in Play + RestartP + HalfT + ETBreak + ShootoutP + FullTime) and
    (t.from = GoalP implies t.to in RestartP + HalfT + ETBreak + FullTime) and
    (t.from = HalfT implies t.to = RestartP) and
    (t.from = ETBreak implies t.to = RestartP) and
    (t.from = ShootoutP implies t.to = FullTime)
}

// C-PHASE-02
assert C_PHASE_02 {
  all g: Goal |
    g.team != g.concededBy and g.kickoffTeam = g.concededBy and g.points = 1 and
    (g.endPeriod = No implies
      (some g.next and
        (some r: Restart | r = g.next and r.kind = Kickoff and r.team = g.concededBy)))
}

// C-PHASE-03
assert C_PHASE_03 {
  all g: Gate |
    (g.to = ETBreak implies
      (g.level = Yes and g.allowed = Yes and g.requiresWinner = Yes and
        some g.closes and g.closes.index in Second + FirstET)) and
    (g.to = ShootoutP implies
      (g.level = Yes and g.requiresWinner = Yes and
        some g.closes and g.closes.index in Second + SecondET)) and
    (g.to = HalfT implies
      (g.from = Play and some g.closes and g.closes.index = First)) and
    (all k: Kick | k.half.index in Second + SecondET)
}

// C-PHASE-04
assert C_PHASE_04 {
  all r: Restart |
    (r.cause = GoalCause implies r.kind = Kickoff) and
    (r.cause = BallOut implies r.kind in ThrowIn + Corner + GoalKick) and
    (r.cause = Foul implies r.kind in FreeKick + Penalty) and
    (r.cause = PeriodStart implies r.kind = Kickoff) and
    r.team = r.entitled
  all p: Possession | some p.origin and p.origin in Restart
    implies (some r: Restart | r = p.origin and p.owner = r.team)
}

// C-PHASE-05
assert C_PHASE_05 {
  (all s: Score |
    s.home = s.goalsHome and s.away = s.goalsAway and
    plus[s.home, s.away] = #Goal) and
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

// C-PHASE-12
assert C_PHASE_12 { all x: Outcome | x.onPitch < 7 implies x.abandoned = Yes }

// C-PHASE-13
assert C_PHASE_13 {
  all x: Outcome | x.abandoned = Yes implies
    ((x.shortOnly = No) implies
      (x.finalFor = 0 and x.finalAgainst = 0)) and
    ((x.shortOnly = Yes) implies
      (((x.liveFor - x.liveAgainst > 3) implies
        (x.finalFor = x.liveFor and x.finalAgainst = x.liveAgainst)) and
      ((x.liveFor - x.liveAgainst <= 3) implies
        (x.finalFor = 3 and x.finalAgainst = 0))))
}

// C-PHASE-14
assert C_PHASE_14 {
  all g: Goal |
    (g.ownGoal = Yes implies
      (g.lastTouchFair = Yes and
       g.lastTouchTeam = g.concededBy and g.scorer.side = g.concededBy)) and
    (g.ownGoal = No implies
      (g.lastTouchTeam = g.team and g.scorer.side = g.team)) and
    (some g.helper implies
      (g.helper.side = g.team and g.helper != g.scorer and
       g.helperAge >= 0 and g.helperAge < 16)) and
    (g.endPeriod = No implies
      (some g.next and
        (some r: Restart | r = g.next and r.kind = Kickoff and r.team = g.concededBy)))
}

// C-PHASE-15
assert C_PHASE_15 {
  all g: Goal |
    g.penalty = Yes implies
      (g.ownGoal = No and g.scorer.side = g.team and no g.helper and
       (some g.taker implies g.taker.side = g.team))
}

// C-PHASE-16
assert C_PHASE_16 { all t: ThrowInStandoff | t.inside = No and t.pulledIn = No }

// C-PHASE-34
assert C_PHASE_34 { all b: GoalKickBox | b.inside = No and b.pulledIn = No }

// C-PHASE-35
assert C_PHASE_35 {
  all s: TeamStandoff |
    (s.kind in ThrowIn + GoalKick + Corner + FreeKick implies
      s.inside = No and s.pulledIn = No) and
    (s.cornerRunnerExempt = Yes implies s.kind = Corner)
}


// C-PHASE-38
assert C_PHASE_38 {
  all x: BallExit |
    x.lockEnd = x.crossedEnd and x.lockEnd = x.ownEnd and
    x.crossOnLine = Yes and x.spotEnd = x.crossedEnd and x.snapped = No and
    x.ownEndFirst != x.ownEndSecond and
    (x.half.index in First + FirstET implies x.ownEnd = x.ownEndFirst) and
    (x.half.index in Second + SecondET implies x.ownEnd = x.ownEndSecond)
}

// C-PHASE-39
assert C_PHASE_39 {
  all c: GoalLineCross |
    (c.verdict = GoalMouth implies c.branch not in Miss + Frame) and
    (c.branch = Miss implies c.verdict not in GoalMouth + Post + Bar) and
    (c.branch = Planned implies c.verdict not in Post + Bar) and
    (c.verdict in Post + Bar implies
      (c.branch not in Miss + Planned and c.preLockedOut = No and
       c.resolvedAsWoodwork = c.lastTouchAttacking and
       (c.lastTouchAttacking = Yes implies
         (c.credited = Yes and c.reboundInside = Yes and
          c.inwardVelocity = Yes and c.shotCleared = Yes)) and
       (c.lastTouchAttacking = No implies c.credited = No)))
}

// C-PHASE-20
assert C_PHASE_20 {
  all x: BallExit |
    x.away != x.defender and x.entitled in x.defender + x.away and
    (x.line = GoalLine implies
      (x.kind in Corner + GoalKick and
       (x.kind = Corner iff x.lastTouch = x.defender) and
       (x.kind = Corner implies x.entitled != x.defender) and
       (x.kind = GoalKick implies x.entitled = x.defender))) and
    (x.line = TouchLine implies
      (x.kind = ThrowIn and
       ((some x.lastTouch) implies x.entitled != x.lastTouch) and
       ((no x.lastTouch and x.loose = No and some x.possession) implies
          x.entitled != x.possession) and
       ((no x.lastTouch and (x.loose = Yes or no x.possession)) implies
          x.entitled = x.away)))
}

// C-PHASE-21
assert C_PHASE_21 {
  all x: BallExit |
    x.spotLine = x.line and x.spotOnCrossedLine = Yes and
    (x.kind = Corner implies x.flagHalf = Yes) and
    (x.kind = ThrowIn implies x.spotAlong = Yes) and
    (x.kind = GoalKick implies x.spotInsetM >= 5)
}

// C-PHASE-22
assert C_PHASE_22 {
  all r: RestartSetup |
    (r.kind in ThrowIn + Corner + FreeKick implies
      (r.takerOutfield = Yes and r.takerKeeper = No and
       r.nearestOutfield = Yes and r.shirtLowest = Yes)) and
    (r.kind = GoalKick implies r.takerKeeper = Yes) and
    (r.kind = Penalty implies r.takerOutfield = Yes)
}

// C-PHASE-23
assert C_PHASE_23 {
  all r: RestartSetup |
    r.pulledIn = No and r.insideOpponents >= 0 and
    (r.kind = Corner implies (r.insideOpponents = 0 and r.goalLineExempt = 0)) and
    (r.kind = FreeKick implies r.insideOpponents <= r.goalLineExempt)
}

// C-PHASE-24
assert C_PHASE_24 {
  all r: RestartSetup |
    (r.kind = Corner and r.cornerNearAim = Yes implies r.aimNearFlag = Yes) and
    (r.kind = Corner and r.cornerFarAim = Yes implies r.aimNearFlag = No) and
    (r.kind = FreeKick and r.indirect = Yes implies r.kickShot = No) and
    (r.kind = Penalty implies (r.penaltyFromMark = Yes and r.kickShot = Yes))
}

// C-PHASE-25
assert C_PHASE_25 {
  all r: RestartSetup | r.waitSeconds = r.baseWait and r.callerShort = No
}

// C-PHASE-26
assert C_PHASE_26 {
  all r: RestartSetup |
    (r.kind in Kickoff + Penalty implies r.holdValue = 0) and
    (r.holdLead = Yes implies r.holdValue >= r.holdBase) and
    (r.holdTrailing = Yes implies r.holdValue <= r.holdBase)
}

// C-PHASE-27
assert C_PHASE_27 {
  all k: KeeperHandling |
    k.saved = Yes implies k.inBox = Yes
  all k: KeeperHandling |
    k.inBox = No and k.saved = No implies k.indirect = No
}

// C-PHASE-28
assert C_PHASE_28 {
  all k: KeeperHandling |
    (k.inBox = Yes and (k.lastByTeammateKick = Yes or k.lastByTeammateThrow = Yes))
    implies k.saved = No
}

// C-PHASE-29
assert C_PHASE_29 {
  all k: KeeperHandling |
    (k.inBox = Yes and k.releasedBySelf = Yes) implies k.saved = No
}

// C-PHASE-30
assert C_PHASE_30 {
  all k: KeeperHandling |
    k.handSeconds > 8 implies k.cornerNearerFlag = Yes
}

// C-PHASE-32
assert C_PHASE_32 {
  all k: KeeperHandling | k.holding = Yes implies k.stripped = No
}

// C-PHASE-36
assert C_PHASE_36 {
  all c: KeeperContest |
    (c.holding = Yes or c.protected = Yes) implies
      (c.stripped = No and c.touchTransferred = No)
}

check C_PHASE_01 for 1 BallExit, 1 Outcome, 2 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_02 for 1 BallExit, 1 Outcome, 1 Transition, 2 Goal, 1 Gate, 2 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_03 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 2 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_04 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 2 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_05 for 1 BallExit, 1 Outcome, 1 Transition, 2 Goal, 1 Gate, 2 Restart, 2 Score, 2 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_06 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 2 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_07 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_08 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_09 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_10 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_11 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_12 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 6 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_13 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 6 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_14 for 1 BallExit, 1 Outcome, 1 Transition, 2 Goal, 1 Gate, 2 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 3 Man, 8 Int, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_15 for 1 BallExit, 1 Outcome, 1 Transition, 2 Goal, 1 Gate, 2 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 3 Man, 8 Int, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_16 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 2 Man, 8 Int, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_34 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 1 ThrowInStandoff, 2 GoalKickBox, 2 Man, 8 Int, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_35 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 1 ThrowInStandoff, 1 GoalKickBox, 2 TeamStandoff, 2 Man, 8 Int, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_36 for 2 KeeperContest, 1 KeeperHandling, 3 Team, 8 Int, 1 RestartSetup, 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 GoalLineCross
check C_PHASE_38 for 1 BallExit, 1 Outcome, 2 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_39 for 1 BallExit, 1 Outcome, 2 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross

check C_PHASE_20 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_21 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_22 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_23 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_24 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_25 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_26 for 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 3 Team, 8 Int, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 RestartSetup, 1 KeeperHandling, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_27 for 1 KeeperHandling, 3 Team, 8 Int, 1 RestartSetup, 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_28 for 1 KeeperHandling, 3 Team, 8 Int, 1 RestartSetup, 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_29 for 1 KeeperHandling, 3 Team, 8 Int, 1 RestartSetup, 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_30 for 1 KeeperHandling, 3 Team, 8 Int, 1 RestartSetup, 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 KeeperContest, 1 GoalLineCross
check C_PHASE_32 for 1 KeeperHandling, 3 Team, 8 Int, 1 RestartSetup, 1 BallExit, 1 Outcome, 1 Transition, 1 Goal, 1 Gate, 1 Restart, 1 Score, 1 Kick, 1 SentOff, 1 Offside, 1 Half, 1 Possession, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 KeeperContest, 1 GoalLineCross

run sanity {
  some Offside
  some p: Possession | some p.origin
  some g: Goal | some g.next
  some h: Half | h.inExtraTime = No
  some x: Outcome | x.abandoned = Yes
  some t: ThrowInStandoff | t.inside = No and t.pulledIn = No
  some b: GoalKickBox | b.inside = No and b.pulledIn = No
  some s: TeamStandoff | s.inside = No and s.pulledIn = No
  some x: BallExit | x.kind = Corner
  some r: RestartSetup | r.kind = Corner
  some k: KeeperHandling | k.handSeconds > 8
  some c: KeeperContest | c.protected = Yes
  some c: GoalLineCross | c.verdict = Post
} for 1 Transition, 2 Goal, 1 Gate, 2 Restart, 1 Score, 1 Kick, 1 SentOff, 2 Offside, 4 Half, 2 Possession, 2 Outcome, 2 Man, 1 ThrowInStandoff, 1 GoalKickBox, 1 TeamStandoff, 1 BallExit, 1 GoalLineCross, 2 RestartSetup, 2 KeeperHandling, 2 KeeperContest, 3 Team, 8 Int
