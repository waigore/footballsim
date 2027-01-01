module season_advance_gate_halts_on_fast

open util/ordering[Date]

sig Date {}

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Fixture {
  date: one Date,
  played: one Bool
}

sig Cycle {
  full: one Bool,
  fixtures: set Fixture
}

sig Save {
  cycles: set Cycle,
  complete: one Bool
}

fact buggy_gate {
  all s: Save | s.complete = Yes implies some c: s.cycles | c.full = No
}

// C-ADV-05
assert C_ADV_05 {
  all s: Save | s.complete = Yes implies (
    some c: s.cycles | c.full = Yes and all f: c.fixtures | f.played = Yes
  )
}

check C_ADV_05 for 3 Save, 3 Cycle, 4 Fixture, 3 Date
