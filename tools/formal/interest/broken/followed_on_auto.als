module interest_followed_on_auto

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
  all f: Fixture | not f.played and
    (f.home in Shortlist.followed or f.away in Shortlist.followed) implies f.watched
}

check C_INT_02 for 4 Fixture, 4 Club, 3 Competition
