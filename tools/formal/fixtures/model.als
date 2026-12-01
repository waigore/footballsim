module fixtures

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

fact fix01 {
  all disj f, g: Fixture |
    (f.competition = g.competition and f.home = g.home and
     f.away = g.away and f.matchday = g.matchday) implies f = g
}

fact fix02 {
  all disj f, g: Fixture |
    f.date = g.date implies
      (f.home != g.home and f.home != g.away and
       f.away != g.home and f.away != g.away)
}

// C-FIX-01
assert C_FIX_01 {
  all disj f, g: Fixture |
    (f.competition = g.competition and f.home = g.home and
     f.away = g.away and f.matchday = g.matchday) implies f = g
}

// C-FIX-02
assert C_FIX_02 {
  all disj f, g: Fixture |
    f.date = g.date implies
      (f.home != g.home and f.home != g.away and
       f.away != g.home and f.away != g.away)
}

check C_FIX_01 for 4 Fixture, 2 Competition, 4 Club, 2 Date
check C_FIX_02 for 4 Fixture, 2 Competition, 4 Club, 2 Date
run sanity { } for 4 Fixture, 2 Competition, 4 Club, 2 Date
