module feeder_network

abstract sig Origin {}
one sig Seed, Ai, God extends Origin {}

sig Division {}

sig Club {
  division: one Division
}

sig Link {
  parent: one Club,
  feeder: one Club,
  origin: one Origin
}

fact populated { some Link }
fact ai_same_division { some l: Link | l.origin = Ai and l.parent != l.feeder
  and l.parent.division = l.feeder.division }

assert C_FEED_07 {
  all l: Link | l.origin = Ai => l.parent.division != l.feeder.division
}

check C_FEED_07 for 4 Club, 5 Link, 3 Division
