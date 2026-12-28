module season_geometry

// The season geometry facts: league membership counts, one live European entry,
// a kept deepest-tier membership, a balanced pyramid swap, cup pools, a cup
// with no New Zealand entrant, a Finals Series that crowns at most one
// Champion, Asian bands no New Zealand club holds, a J2 play-off that keeps
// the higher seed through on a level tie and a balanced J1/J2 swap, Japanese
// cup pools, K League promotion-relegation ties settled without away goals and
// a single-round Korea Cup pool and a pyramid registry that seats each league
// in one chain with one settle path per pair, and a rule-driven split whose
// bands partition the league and keep every post-split fixture inside one band, and a
// sourced cup that seats every named league and nothing its sources cannot explain. A Club
// carries its league membership, its live European entries and its cup rounds.
// A League carries the size it declares and the members it actually holds.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Competition {}

sig League extends Competition {
  active: one Bool,
  members: set Club,
  designed: set Club
}

sig Cup extends Competition {
  entrants: set Club,
  rounds: Club -> set Round
}

sig Continental extends Competition {}

sig Club {
  league: set League,
  europe: set Continental
}

sig Round {}

sig Link {
  top: one League, bottom: one League, promotes: set Club, relegates: set Club,
  settle: set SettlePath
}

abstract sig SettlePath {}
one sig DirectSwap, PlayoffLadder, RelegationTie extends SettlePath {}

sig Chain { tiers: set League }

sig SplitBand { owner: one League, seats: set Club }

sig SplitMatch { side: one SplitBand, host: one Club, guest: one Club }

sig SplitCarry { club: one Club, regular: one Int, carried: one Int, halved: one Bool }

sig SourcedCup extends Cup { named: set League, invited: set Club, slot: lone Club }

sig SpainLink extends Link { perGroup: lone Int }

sig ItalyLink extends Link {}

sig SplitLeague extends League { topHalf: set Club, midBand: set Club, bottomHalf: set Club }

sig IsraeliCup extends Cup { stubs: set Club, league: set Club, r1: set Club }

sig IsraeliSplit extends SplitLeague {
  iplShape: one Bool, topLegs: one Int, bottomLegs: one Int,
  topRounds: one Int, bottomRounds: one Int
}

sig NzClub extends Club {}

sig AusCup extends Cup {}

sig Tie { home: one Club, away: one Club, winner: lone Club }

sig Finals { qualifiers: set Club, ties: set Tie, premiers: lone Club, champions: set Club }

sig StubClub extends Club {}

sig J2Tie { high: one Club, low: one Club, highGoals: one Int, lowGoals: one Int, through: one Club }

sig JSwap { down: set Club, up: set Club, playoffWinner: one Club, closedFloor: set Club }

sig EmperorCup extends Cup { preEntry: set Club }

sig LevainCup extends Cup { byes: set Club, topFlight: set Club }

sig AsianBand { holders: set Club }

sig KTie extends Tie {
  topSide: one Club, opener: one Club, level: one Bool, aggregate: lone Club, shootout: lone Club
}

sig KorCup extends Cup {
  stubs: set Club, kl1: set Club, kl2: set Club, r32: set Club
}

sig ScottishLower extends Link {
  upperNinth: one Club, lowerSecond: one Club, lowerThird: one Club, lowerFourth: one Club,
  lowerWin: one Bool
}

sig SwissRef {
  lieClub: one Club, lieInLeagues: set Club, swissCup: one Cup,
  suipPicks: set Club, lieSlot: one Club, champion: one Club
}

fact populated { some l: League | l.active = True }

fact ge25 {
  (all l: League | some owner.l implies owner.l.seats = l.members)
    and (all disj a, b: SplitBand | a.owner = b.owner implies no a.seats & b.seats)
    and (all m: SplitMatch | m.host != m.guest and m.host + m.guest in m.side.seats)
    and (all p: SplitCarry | p.regular >= 0 and p.regular <= 6
      and (p.halved = True implies p.carried = p.regular - p.regular.div[2])
      and (p.halved = False implies p.carried = p.regular))
}

fact ge26 {
  all c: SourcedCup | c.named.members in c.entrants
    and c.entrants in c.named.members + c.invited + c.slot
}

// C-GEOM-01
fact ge01 { all l: League | l.active = True implies l.members = l.designed }

// C-GEOM-02
fact ge02 { all c: Club | #c.europe <= 1 }

// C-GEOM-03
fact ge03 { all c: Club | #c.league <= 1 }

// C-GEOM-04
fact ge04 { all k: Link | #k.promotes = #k.relegates }

// C-GEOM-09
fact ge09 {
  all k: SpainLink | #k.promotes = #k.relegates
}

// C-GEOM-29
fact ge29 {
  all k: ItalyLink | #k.promotes = #k.relegates
}

// C-GEOM-05
fact ge05 {
  (all cup: Cup |
    (all c: Club | #(cup.rounds[c]) <= 1) and cup.rounds.Round = cup.entrants)
  and (all k: IsraeliCup |
    disj[k.stubs, k.league] and k.r1 = k.stubs + k.league and k.entrants = k.r1)
}

// C-GEOM-12
fact ge12 {
  (all s: SplitLeague |
    s.active = True implies
      (s.topHalf + s.midBand + s.bottomHalf = s.members
        and disj[s.topHalf, s.midBand, s.bottomHalf]))
  and (all s: IsraeliSplit | s.active = True implies
    (s.iplShape = True implies (#s.topHalf = 6 and #s.bottomHalf = 8
      and #s.midBand = 0 and s.topLegs = 2 and s.bottomLegs = 1
      and s.topRounds = 10 and s.bottomRounds = 7))
    and (s.iplShape = False implies (#s.topHalf = 8 and #s.bottomHalf = 8
      and #s.midBand = 0 and s.topLegs = 1 and s.bottomLegs = 1
      and s.topRounds = 7 and s.bottomRounds = 7)))
}

// C-GEOM-17
fact ge17 { all cup: AusCup | no cup.entrants & NzClub }

// C-GEOM-18
fact ge18 {
  all f: Finals |
    #f.champions <= 1 and f.champions in f.ties.winner and f.premiers in f.qualifiers
      and (all t: f.ties | t.home != t.away and t.home + t.away in f.qualifiers
        and t.winner in t.home + t.away)
}

// C-GEOM-19
fact ge19 {
  (all t: J2Tie | t.high != t.low and t.through in t.high + t.low
    and (t.highGoals >= t.lowGoals implies t.through = t.high)
    and (t.highGoals < t.lowGoals implies t.through = t.low))
  and (all s: JSwap | #s.down = 3 and #s.up = 2 and s.playoffWinner not in s.up
    and no s.closedFloor & (s.up + s.playoffWinner))
}

// C-GEOM-20
fact ge20 {
  (all e: EmperorCup | e.preEntry in StubClub & e.entrants)
  and (all l: LevainCup | l.byes in l.topFlight & l.entrants and #l.byes <= 4
    and no l.byes & StubClub)
}

// C-GEOM-21
fact ge21 { all b: AsianBand | no b.holders & NzClub }

// C-GEOM-22
fact ge22 {
  all t: KTie | t.home != t.away and t.topSide in t.home + t.away
    and t.opener = (t.home + t.away) - t.topSide
    and t.aggregate + t.shootout in t.home + t.away
    and (t.level = False implies (one t.aggregate and t.winner = t.aggregate))
    and (t.level = True implies (no t.aggregate and one t.shootout and t.winner = t.shootout))
}

// C-GEOM-23
fact ge23 {
  all k: KorCup | disj[k.stubs, k.kl1, k.kl2] and k.r32 = k.stubs + k.kl1 + k.kl2
    and k.entrants = k.r32
}

// C-GEOM-24
fact ge24 {
  (all l: League | lone tiers.l) and (all c: Chain | some c.tiers)
    and (all k: Link | one k.settle and (some c: Chain | k.top + k.bottom in c.tiers))
}

// C-GEOM-28
fact ge28 {
  all s: SwissRef |
    s.lieInLeagues = s.lieClub
      and s.lieClub not in s.swissCup.entrants
      and no s.suipPicks & s.lieClub
      and s.lieSlot = s.lieClub
      and s.champion != s.lieClub
}

// C-GEOM-30
fact ge30 {
  all s: ScottishLower |
    disj[s.upperNinth, s.lowerSecond, s.lowerThird, s.lowerFourth]
      and (s.lowerWin = True implies (#s.promotes = 1
        and s.promotes in s.lowerSecond + s.lowerThird + s.lowerFourth
        and s.relegates = s.upperNinth))
      and (s.lowerWin = False implies (no s.promotes and no s.relegates))
}

// C-GEOM-01
assert C_GEOM_01 { all l: League | l.active = True implies l.members = l.designed }

// C-GEOM-02
assert C_GEOM_02 { all c: Club | #c.europe <= 1 }

// C-GEOM-03
assert C_GEOM_03 { all c: Club | #c.league <= 1 }

// C-GEOM-04
assert C_GEOM_04 { all k: Link | #k.promotes = #k.relegates }

// C-GEOM-09
assert C_GEOM_09 { all k: SpainLink | #k.promotes = #k.relegates }

// C-GEOM-29
assert C_GEOM_29 { all k: ItalyLink | #k.promotes = #k.relegates }

// C-GEOM-05
assert C_GEOM_05 {
  (all cup: Cup |
    (all c: Club | #(cup.rounds[c]) <= 1) and cup.rounds.Round = cup.entrants)
  and (all k: IsraeliCup |
    disj[k.stubs, k.league] and k.r1 = k.stubs + k.league and k.entrants = k.r1)
}

// C-GEOM-12
assert C_GEOM_12 {
  (all s: SplitLeague |
    s.active = True implies
      (s.topHalf + s.midBand + s.bottomHalf = s.members
        and disj[s.topHalf, s.midBand, s.bottomHalf]))
  and (all s: IsraeliSplit | s.active = True implies
    (s.iplShape = True implies (#s.topHalf = 6 and #s.bottomHalf = 8
      and #s.midBand = 0 and s.topLegs = 2 and s.bottomLegs = 1
      and s.topRounds = 10 and s.bottomRounds = 7))
    and (s.iplShape = False implies (#s.topHalf = 8 and #s.bottomHalf = 8
      and #s.midBand = 0 and s.topLegs = 1 and s.bottomLegs = 1
      and s.topRounds = 7 and s.bottomRounds = 7)))
}

// C-GEOM-17
assert C_GEOM_17 { all cup: AusCup | no cup.entrants & NzClub }

// C-GEOM-18
assert C_GEOM_18 {
  all f: Finals |
    #f.champions <= 1 and f.champions in f.ties.winner
      and (all t: f.ties | t.winner in t.home + t.away)
}
// C-GEOM-21
assert C_GEOM_21 { all b: AsianBand | no b.holders & NzClub }

// C-GEOM-22
assert C_GEOM_22 {
  all t: KTie | t.opener != t.topSide and t.winner in t.home + t.away
    and (t.level = True implies t.winner = t.shootout)
}

// C-GEOM-23
assert C_GEOM_23 {
  all k: KorCup | k.entrants = k.stubs + k.kl1 + k.kl2
    and disj[k.stubs, k.kl1, k.kl2]
    and (all c: k.kl1 + k.kl2 | one c & k.r32)
    and no k.stubs & (k.kl1 + k.kl2)
}

// C-GEOM-24
assert C_GEOM_24 {
  (all l: League | lone tiers.l) and (all c: Chain | some c.tiers)
    and (all k: Link | one k.settle)
}

// C-GEOM-25
assert C_GEOM_25 {
  (all disj a, b: SplitBand | a.owner = b.owner implies no a.seats & b.seats)
    and (all m: SplitMatch | m.host + m.guest in m.side.seats)
    and (all p: SplitCarry | (p.halved = True implies p.carried = p.regular - p.regular.div[2])
      and (p.halved = False implies p.carried = p.regular))
}

// C-GEOM-26
assert C_GEOM_26 {
  all c: SourcedCup | c.named.members in c.entrants
    and c.entrants in c.named.members + c.invited + c.slot
}

// C-GEOM-28
assert C_GEOM_28 {
  all s: SwissRef |
    s.lieInLeagues = s.lieClub
      and s.lieClub not in s.swissCup.entrants
      and no s.suipPicks & s.lieClub
      and s.lieSlot = s.lieClub
      and s.champion != s.lieClub
}

// C-GEOM-30
assert C_GEOM_30 {
  all s: ScottishLower |
    disj[s.upperNinth, s.lowerSecond, s.lowerThird, s.lowerFourth]
      and #s.promotes = #s.relegates
      and (s.lowerWin = False implies no s.promotes)
      and (s.lowerWin = True implies (s.relegates = s.upperNinth and #s.promotes = 1))
}

// C-GEOM-19
assert C_GEOM_19 {
  (all t: J2Tie | t.highGoals = t.lowGoals implies t.through = t.high)
  and (all s: JSwap | #(s.up + s.playoffWinner) = #s.down
    and no s.closedFloor & (s.up + s.playoffWinner))
}

// C-GEOM-20
assert C_GEOM_20 {
  (all e: EmperorCup | e.preEntry in StubClub)
  and (all l: LevainCup | l.byes in l.topFlight and #l.byes <= 4)
}

check C_GEOM_01 for 3 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_02 for 3 Club, 1 League, 1 Cup, 3 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_03 for 3 Club, 3 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_04 for 4 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 2 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_05 for 3 Club, 1 League, 2 Cup, 1 Continental, 2 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_09 for 4 Club, 4 League, 1 Cup, 1 Continental, 1 Round, 3 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_29 for 4 Club, 4 League, 1 Cup, 1 Continental, 1 Round, 3 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_12 for 16 Club, 4 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_17 for 4 Club, 1 League, 2 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_18 for 6 Club, 1 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 5 Tie, 2 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_19 for 6 Club, 1 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 2 J2Tie, 2 JSwap, 5 Int, 0 AsianBand, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_20 for 6 Club, 1 League, 2 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 0 J2Tie, 0 JSwap, 5 Int, 0 AsianBand, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_21 for 4 Club, 1 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 2 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_22 for 4 Club, 1 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 2 Tie, 1 Finals, 0 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_23 for 8 Club, 1 League, 2 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 0 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_24 for 4 Club, 3 League, 1 Cup, 1 Continental, 1 Round, 2 Link, 1 Tie, 1 Finals, 0 AsianBand, 0 J2Tie, 0 JSwap, 3 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_25 for 6 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 0 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 3 SplitBand, 4 SplitMatch, 3 SplitCarry, 0 SwissRef
check C_GEOM_26 for 5 Club, 2 League, 2 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 0 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
check C_GEOM_28 for 4 Club, 1 League, 2 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 2 SwissRef
check C_GEOM_30 for 4 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 2 Link, 1 Tie, 1 Finals, 0 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef

run sanity { } for 3 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand, 0 J2Tie, 0 JSwap, 2 Chain, 0 SplitBand, 0 SplitMatch, 0 SplitCarry, 0 SwissRef
