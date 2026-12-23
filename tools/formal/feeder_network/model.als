module feeder_network

// The feeder network facts: a link joins two distinct clubs, at most one live
// link joins a pair, the affiliations form no retainer loop, and each
// affiliated pair pays at most one balanced retainer per season, and a
// loan-back sale commits the sale and its return loan together.

abstract sig Kind {}
one sig Multi, Affiliation, Pact extends Kind {}

sig Club {}

sig Season {}

sig Link {
  parent: one Club,
  feeder: one Club,
  kind: one Kind
}

sig Retainer {
  link: one Link,
  season: one Season,
  debit: one Int,
  credit: one Int
}

sig Player {
  holder: set Club,
  at: one Club
}

sig Loan {
  parent: one Club,
  loanee: one Club,
  who: one Player
}

sig Sale {
  seller: one Club,
  buyer: one Club,
  player: one Player,
  back: lone Loan
}

sig Asked in Sale {}

fun affiliated: Club -> Club {
  { p, f: Club | some l: Link | l.kind = Affiliation and l.parent = p and l.feeder = f }
}

fact populated { some Link }

// C-FEED-01: distinct ends, one link per pair, no affiliation loop.
fact feed01 {
  all l: Link | l.parent != l.feeder
  all disj a, b: Link | a.parent + a.feeder != b.parent + b.feeder
  no c: Club | c in c.^affiliated
}

// C-FEED-02: an affiliation pays one balanced retainer per season.
fact feed02 {
  all r: Retainer | r.link.kind = Affiliation and r.credit > 0 and plus[r.debit, r.credit] = 0
  all disj r1, r2: Retainer | not (r1.link = r2.link and r1.season = r2.season)
}

// C-FEED-03: a loan-back sale commits the sale and the return loan together.
fact feed03 {
  all s: Sale | s.seller != s.buyer
  all s: Sale | s in Asked iff some s.back
  all s: Sale, l: s.back | l.parent = s.buyer and l.loanee = s.seller and l.who = s.player
    and s.player.holder = s.buyer and s.player.at = s.seller
}

// C-FEED-01
assert C_FEED_01 {
  all l: Link | l.parent != l.feeder
  all disj a, b: Link | a.parent + a.feeder != b.parent + b.feeder
  no c: Club | c in c.^affiliated
}

// C-FEED-02
assert C_FEED_02 {
  all r: Retainer | plus[r.debit, r.credit] = 0
  all disj r1, r2: Retainer | not (r1.link = r2.link and r1.season = r2.season)
}

// C-FEED-03
assert C_FEED_03 {
  all s: Asked | one s.back and s.back.parent = s.buyer and s.back.loanee = s.seller
    and one s.player.holder and s.player.holder = s.buyer and s.player.at = s.seller
  all s: Sale - Asked | no s.back
}

check C_FEED_01 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale
check C_FEED_02 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale
check C_FEED_03 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale

run sanity { } for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale
