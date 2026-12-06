module season_advance_target_missed

open util/ordering[Date]

sig Date {}

sig Run {
  target: one Date,
  end: one Date
}

// C-ADV-02
assert C_ADV_02 {
  all r: Run | r.end = r.target
}

check C_ADV_02 for 2 Run, 3 Date
