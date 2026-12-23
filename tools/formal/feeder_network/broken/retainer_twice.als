module feeder_network

// C-FEED-02 broken: a link may pay two retainers in one season.
abstract sig Kind {}
one sig Multi, Affiliation, Pact extends Kind {}
sig Club {}
sig Season {}
sig Link { parent: one Club, feeder: one Club, kind: one Kind }
sig Retainer { link: one Link, season: one Season, debit: one Int, credit: one Int }
fact populated { some Link }
fact balanced { all r: Retainer | plus[r.debit, r.credit] = 0 }
assert C_FEED_02 { all disj r1, r2: Retainer | not (r1.link = r2.link and r1.season = r2.season) }
check C_FEED_02 for 4 Club, 5 Link, 2 Season, 4 Retainer
