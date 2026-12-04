module stamina_law_auto_diverges

open util/ordering[Condition]

sig Condition {}

sig AutoPath {
  startReading: one Condition,
  watched: one Condition,
  auto: one Condition
}

// Broken: the auto path may land away from the watched law's reading.
fact auto_diverges {
  some a: AutoPath | a.auto != a.watched
}

// C-STAM-08
assert C_STAM_08 {
  all a: AutoPath | a.auto = a.watched
}

check C_STAM_08 for 3 AutoPath, 8 Condition
