module feeder_network

abstract sig Kind {}
one sig Multi, Affiliation, Pact extends Kind {}

abstract sig Origin {}
one sig Seed, Ai, God extends Origin {}

sig Country {}
sig Division {}
sig Club {
  rep: one Int,
  tier: one Int,
  country: one Country,
  division: one Division
}

sig Link {
  parent: one Club,
  feeder: one Club,
  kind: one Kind,
  origin: one Origin
}

sig Cooling {
  cp: one Club,
  cf: one Club
}

sig Season {}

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

fun parentLinks[c: Club]: set Link { { l: Link | l.parent = c } }

fun feederLinks[c: Club]: set Link { { l: Link | l.feeder = c } }

fact populated { some Link }

fact feed01 {
  all l: Link | l.parent != l.feeder
  all disj a, b: Link | a.parent + a.feeder != b.parent + b.feeder
  no c: Club | c in c.^affiliated
}

fact feed02 {
  all r: Retainer | r.link.kind = Affiliation and r.credit > 0 and plus[r.debit, r.credit] = 0
  all disj r1, r2: Retainer | not (r1.link = r2.link and r1.season = r2.season)
}

fact feed03 {
  all s: Sale | s.seller != s.buyer
  all s: Sale | s in Asked iff some s.back
  all s: Sale, l: s.back | l.parent = s.buyer and l.loanee = s.seller and l.who = s.player
    and s.player.holder = s.buyer and s.player.at = s.seller
}

fact feed07 {
  all l: Link | l.origin = Ai => (
    #parentLinks[l.parent] <= 2 and #feederLinks[l.feeder] <= 1
    and ((l.parent.country = l.feeder.country and l.parent.tier >= 0
        and l.feeder.tier >= 0)
      implies (l.parent.tier < l.feeder.tier and l.parent.division != l.feeder.division))
    and minus[l.parent.rep, l.feeder.rep] >= 2
    and no c: Cooling | c.cp = l.parent and c.cf = l.feeder
  )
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

// C-FEED-07
assert C_FEED_07 {
  all l: Link | l.origin = Ai => (
    #parentLinks[l.parent] <= 2 and #feederLinks[l.feeder] <= 1
    and ((l.parent.country = l.feeder.country and l.parent.tier >= 0
        and l.feeder.tier >= 0)
      implies (l.parent.tier < l.feeder.tier and l.parent.division != l.feeder.division))
    and minus[l.parent.rep, l.feeder.rep] >= 2
    and no c: Cooling | c.cp = l.parent and c.cf = l.feeder
  )
}

check C_FEED_01 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale, 4 Cooling, 4 Country, 4 Division, 5 Int
check C_FEED_02 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale, 4 Cooling, 4 Country, 4 Division, 5 Int
check C_FEED_03 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale, 4 Cooling, 4 Country, 4 Division, 5 Int
check C_FEED_07 for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale, 4 Cooling, 4 Country, 4 Division, 5 Int

run sanity { } for 4 Club, 5 Link, 2 Season, 4 Retainer, 3 Player, 3 Loan, 3 Sale, 4 Cooling, 4 Country, 4 Division, 5 Int
