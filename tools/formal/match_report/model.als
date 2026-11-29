module match_report

// The match report's send-off facts: what a finished fixture's event log may say
// about one player's bookings. A Man carries the bookings the report shows, the
// ONE send-off minute (none means he finishes) and the minutes he is named. A
// Report is the log both outcome paths write.

sig Man {
  yellow: set Int,
  sentOff: lone Int,
  secondYellow: lone Int,
  involved: set Int
}

sig Report { men: set Man }

// Every minute a report writes lies inside the match.
fact withinMatch {
  all r: Report, m: r.men | all t: m.involved + m.yellow | t >= 1 and t <= 120
}

// C-MATCH-09
fact match09 {
  all r: Report, m: r.men |
    (some m.secondYellow implies
      (m.sentOff = m.secondYellow and some m.yellow and m.secondYellow > min[m.yellow]))
}

// C-MATCH-10
fact match10 { all r: Report, m: r.men | #(m.yellow) <= 1 }

// C-MATCH-09
assert C_MATCH_09 {
  all r: Report, m: r.men |
    (some m.secondYellow implies
      (m.sentOff = m.secondYellow and some m.yellow and m.secondYellow > min[m.yellow]))
}

// C-MATCH-10
assert C_MATCH_10 { all r: Report, m: r.men | #(m.yellow) <= 1 }

check C_MATCH_09 for 4 Man, 1 Report, 4 Int
check C_MATCH_10 for 4 Man, 1 Report, 4 Int

run sanity { } for 3 Man, 1 Report, 4 Int
