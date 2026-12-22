module season_geometry

// The season geometry facts: league membership counts, one live European entry,
// a kept deepest-tier membership, a balanced pyramid swap, cup pools, a cup
// with no New Zealand entrant and a Finals Series that crowns at most one
// Champion and Asian bands no New Zealand club holds. A Club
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

sig Link { top: one League, bottom: one League, promotes: set Club, relegates: set Club }

sig SpainLink extends Link { perGroup: lone Int }

sig SplitLeague extends League { topHalf: set Club, midBand: set Club, bottomHalf: set Club }

sig NzClub extends Club {}

sig AusCup extends Cup {}

sig Tie { home: one Club, away: one Club, winner: lone Club }

sig Finals { qualifiers: set Club, ties: set Tie, premiers: lone Club, champions: set Club }

sig AsianBand { holders: set Club }

fact populated { some l: League | l.active = True }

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

// C-GEOM-05
fact ge05 {
  all cup: Cup |
    (all c: Club | #(cup.rounds[c]) <= 1) and cup.rounds.Round = cup.entrants
}

// C-GEOM-12
fact ge12 {
  all s: SplitLeague |
    s.active = True implies
      (s.topHalf + s.midBand + s.bottomHalf = s.members
        and disj[s.topHalf, s.midBand, s.bottomHalf])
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
fact ge19 { all b: AsianBand | no b.holders & NzClub }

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

// C-GEOM-05
assert C_GEOM_05 {
  all cup: Cup |
    (all c: Club | #(cup.rounds[c]) <= 1) and cup.rounds.Round = cup.entrants
}

// C-GEOM-12
assert C_GEOM_12 {
  all s: SplitLeague |
    s.active = True implies
      (s.topHalf + s.midBand + s.bottomHalf = s.members
        and disj[s.topHalf, s.midBand, s.bottomHalf])
}

// C-GEOM-17
assert C_GEOM_17 { all cup: AusCup | no cup.entrants & NzClub }

// C-GEOM-18
assert C_GEOM_18 {
  all f: Finals |
    #f.champions <= 1 and f.champions in f.ties.winner
      and (all t: f.ties | t.winner in t.home + t.away)
}
// C-GEOM-19
assert C_GEOM_19 { all b: AsianBand | no b.holders & NzClub }

check C_GEOM_01 for 3 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_02 for 3 Club, 1 League, 1 Cup, 3 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_03 for 3 Club, 3 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_04 for 4 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 2 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_05 for 3 Club, 1 League, 2 Cup, 1 Continental, 2 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_09 for 4 Club, 4 League, 1 Cup, 1 Continental, 1 Round, 3 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_12 for 12 Club, 4 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_17 for 4 Club, 1 League, 2 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
check C_GEOM_18 for 6 Club, 1 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 5 Tie, 2 Finals, 1 AsianBand
check C_GEOM_19 for 4 Club, 1 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 2 AsianBand

run sanity { } for 3 Club, 2 League, 1 Cup, 1 Continental, 1 Round, 1 Link, 1 Tie, 1 Finals, 1 AsianBand
