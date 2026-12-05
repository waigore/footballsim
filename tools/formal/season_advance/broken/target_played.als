module season_advance_target_played

open util/ordering[Date]

sig Date {}

sig Fixture {
  date: one Date
}

sig Run {
  target: one Date,
  resolved: set Fixture
}

// C-ADV-03
assert C_ADV_03 {
  all r: Run, f: Fixture | f in r.resolved implies lt[f.date, r.target]
}

check C_ADV_03 for 2 Run, 3 Fixture, 4 Date
