module interest

// The interest model: a save keeps one shortlist of followed clubs and it
// covers every competition, so a followed club's cup night can never auto-sim
// behind the player's back.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}
sig Competition {}
sig Fixture {
  competition: one Competition,
  home: one Club,
  away: one Club,
  played: one Bool,
  watched: one Bool
}

one sig Shortlist {
  followed: set Club
}

fact int02 {
  all f: Fixture | (f.played = False and
    (f.home in Shortlist.followed or f.away in Shortlist.followed)) implies
    f.watched = True
}

// C-INT-02
assert C_INT_02 {
  all f: Fixture | (f.played = False and
    (f.home in Shortlist.followed or f.away in Shortlist.followed)) implies
    f.watched = True
}

check C_INT_02 for 4 Fixture, 4 Club, 3 Competition
run sanity { } for 4 Fixture, 4 Club, 3 Competition
