module fixtures_same_date_clash

sig Club {}
sig Date {}

sig Fixture {
  home: one Club,
  away: one Club,
  date: one Date
}

// C-FIX-02
assert C_FIX_02 {
  all disj f, g: Fixture |
    f.date = g.date implies
      (f.home != g.home and f.home != g.away and
       f.away != g.home and f.away != g.away)
}

check C_FIX_02 for 4 Fixture, 4 Club, 2 Date
