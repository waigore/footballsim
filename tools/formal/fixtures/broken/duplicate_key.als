module fixtures_duplicate_key

sig Competition {}
sig Club {}
sig Date {}

sig Fixture {
  competition: one Competition,
  home: one Club,
  away: one Club,
  matchday: one Int,
  date: one Date
}

// C-FIX-01
assert C_FIX_01 {
  all disj f, g: Fixture |
    (f.competition = g.competition and f.home = g.home and
     f.away = g.away and f.matchday = g.matchday) implies f = g
}

check C_FIX_01 for 4 Fixture, 2 Competition, 4 Club, 2 Date
