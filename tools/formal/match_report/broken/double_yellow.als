module match_report_broken_double_yellow

// Broken variant: the one-yellow-per-player fact is removed, so a report may
// show the same man booked twice. The model must produce a counterexample for
// C-MATCH-10.

sig Man {
  yellow: set Int,
  sentOff: lone Int,
  secondYellow: lone Int,
  involved: set Int
}

sig Report { men: set Man }

fact someDouble { some m: Man | #(m.yellow) >= 2 }

// C-MATCH-10
assert C_MATCH_10 { all r: Report, m: r.men | #(m.yellow) <= 1 }

check C_MATCH_10 for 3 Man, 1 Report, 4 Int
