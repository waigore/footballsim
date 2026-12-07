module season_advance_stop_outside

open util/ordering[Date]

sig Date {}

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Run {
  start: one Date,
  target: one Date,
  end: one Date,
  stopped: one Bool
}

// Bug: a stopped run is allowed to settle past its target.
fact buggy_stop {
  all r: Run | r.end = r.target or (
    r.stopped = Yes and gte[r.end, r.start]
  )
}

// C-ADV-02
assert C_ADV_02 {
  all r: Run | r.end = r.target or (
    r.stopped = Yes and gte[r.end, r.start] and lte[r.end, r.target]
  )
}

check C_ADV_02 for 2 Run, 4 Date
