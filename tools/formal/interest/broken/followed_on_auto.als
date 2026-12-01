module interest_followed_on_auto

// The plant: a followed club's unplayed fixture is left on AUTO, so the rule
// below must fail. No fact pins the watch flag, so the solver may set it False.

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

// C-INT-02
assert C_INT_02 {
  all f: Fixture | (f.played = False and
    (f.home in Shortlist.followed or f.away in Shortlist.followed)) implies
    f.watched = True
}

check C_INT_02 for 4 Fixture, 4 Club, 3 Competition
