module season_advance_step_skips

open util/ordering[Date]

sig Date {}

sig Step {
  from: one Date,
  to: one Date
}

// C-ADV-01
assert C_ADV_01 {
  all s: Step | s.to = s.from.next
}

check C_ADV_01 for 2 Step, 3 Date
