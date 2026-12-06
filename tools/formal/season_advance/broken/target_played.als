module season_advance_target_played

open util/ordering[Date]

sig Date {}

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Fixture {
  date: one Date
}

sig Run {
  start: one Date,
  target: one Date,
  end: one Date,
  stopped: one Bool,
  resolved: set Fixture
}

// C-ADV-03
assert C_ADV_03 {
  all r: Run | lte[r.end, r.target] and
    (all f: Fixture | f in r.resolved implies lt[f.date, r.end])
}

check C_ADV_03 for 2 Run, 3 Fixture, 5 Date
