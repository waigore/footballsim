module feeder_network

// C-FEED-01 broken: a link may join a club to itself.
abstract sig Kind {}
one sig Multi, Affiliation, Pact extends Kind {}
sig Club {}
sig Link { parent: one Club, feeder: one Club, kind: one Kind }
fact populated { some Link }
assert C_FEED_01 { all l: Link | l.parent != l.feeder }
check C_FEED_01 for 4 Club, 5 Link
