module match_report_broken_second_yellow_with_no_first

// Broken variant: the "second booking follows the first" fact is removed, so a
// man may be sent off for a second booking with no earlier yellow. The model
// must produce a counterexample for C-MATCH-09.

sig Man {
  yellow: set Int,
  sentOff: lone Int,
  secondYellow: lone Int,
  involved: set Int
}

sig Report { men: set Man }

fact someSecond { some m: Man | some m.secondYellow and no m.yellow }

// C-MATCH-09
assert C_MATCH_09 {
  all r: Report, m: r.men |
    (some m.secondYellow implies
      (m.sentOff = m.secondYellow and some m.yellow and m.secondYellow > min[m.yellow]))
}

check C_MATCH_09 for 3 Man, 1 Report, 4 Int
