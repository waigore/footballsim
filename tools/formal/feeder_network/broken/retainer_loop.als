module feeder_network

// C-FEED-01 broken: affiliations may close a retainer loop.
abstract sig Kind {}
one sig Multi, Affiliation, Pact extends Kind {}
sig Club {}
sig Link { parent: one Club, feeder: one Club, kind: one Kind }
fun affiliated: Club -> Club {
  { p, f: Club | some l: Link | l.kind = Affiliation and l.parent = p and l.feeder = f }
}
fact populated { some Link }
fact feed01 { all l: Link | l.parent != l.feeder }
assert C_FEED_01 { no c: Club | c in c.^affiliated }
check C_FEED_01 for 4 Club, 5 Link
