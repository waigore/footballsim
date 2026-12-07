module season_advance

open util/ordering[Date]

sig Date {}

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Fixture {
  date: one Date,
  played: one Bool
}

sig Step {
  from: one Date,
  to: one Date
}

sig Run {
  start: one Date,
  target: one Date,
  end: one Date,
  stopped: one Bool,
  resolved: set Fixture
}

fact day_by_day {
  all s: Step | s.to = s.from.next
}

fact landed_bounds {
  all r: Run | r.end = r.target or (
    r.stopped = Yes and gte[r.end, r.start] and lte[r.end, r.target]
  )
}

fact lands_no_later {
  all r: Run | lte[r.end, r.target]
}

fact exclusive_landed {
  all r: Run, f: Fixture | f in r.resolved implies lt[f.date, r.end]
}

// C-ADV-01
assert C_ADV_01 {
  all s: Step | s.to = s.from.next
}

// C-ADV-02
assert C_ADV_02 {
  all r: Run | r.end = r.target or (
    r.stopped = Yes and gte[r.end, r.start] and lte[r.end, r.target]
  )
}

// C-ADV-03
assert C_ADV_03 {
  all r: Run | lte[r.end, r.target] and
    (all f: Fixture | f in r.resolved implies lt[f.date, r.end])
}

check C_ADV_01 for 3 Step, 3 Date, 3 Fixture, 3 Run
check C_ADV_02 for 3 Run, 3 Fixture, 4 Date, 3 Step
check C_ADV_03 for 3 Run, 4 Fixture, 5 Date, 3 Step

run sanity {
  some s: Step | lt[s.from, s.to]
  some r: Run | lt[first, r.target]
  some f: Fixture | f.played = Yes
} for 3 Step, 3 Run, 4 Fixture, 5 Date
