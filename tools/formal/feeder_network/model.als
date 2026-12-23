module feeder_network

// The feeder network facts: a link joins two distinct clubs, at most one live
// link joins a pair, the affiliations form no retainer loop, and each
// affiliated pair pays at most one balanced retainer per season.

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

check C_FEED_01 for 4 Club, 5 Link, 2 Season, 4 Retainer
check C_FEED_02 for 4 Club, 5 Link, 2 Season, 4 Retainer

run sanity { } for 4 Club, 5 Link, 2 Season, 4 Retainer
