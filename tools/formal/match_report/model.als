module match_report

// The match report's facts: what a finished fixture's event log may say about
// one player's bookings, and what an own-goal tag may claim. A Man carries the
// bookings the report shows, the ONE send-off minute (none means he finishes),
// the minutes he is named and whether he put one in his own net. A Side is a
// club; a Goal row carries its gaining side, the tagged defender's side, an
// own-goal flag and whether it was also a penalty. A Report is the log both
// outcome paths write.

sig Side {}

sig Man {
  side: one Side,
  yellow: set Int,
  sentOff: lone Int,
  secondYellow: lone Int,
  involved: set Int,
  ownGoals: set Int
}

sig Goal {
  gaining: one Side,
  conceding: one Side,
  defender: lone Side,
  own: one Bool,
  penalty: one Bool,
  minute: one Int
}

sig Report { men: set Man, goals: set Goal }

abstract sig Bool {}
one sig Yes, No extends Bool {}

// Every minute a report writes lies inside the match.
fact withinMatch {
  all r: Report, m: r.men | all t: m.involved + m.yellow + m.ownGoals | t >= 1 and t <= 120
}

// C-MATCH-09
fact match09 {
  all r: Report, m: r.men |
    (some m.secondYellow implies
      (m.sentOff = m.secondYellow and some m.yellow and m.secondYellow > min[m.yellow]))
}

// C-MATCH-10
fact match10 { all r: Report, m: r.men | #(m.yellow) <= 1 }

// C-MATCH-27
fact match27 {
  all r: Report, g: r.goals |
    (g.own = Yes implies
      (g.gaining != g.conceding and g.defender = g.conceding and g.penalty = No))
}

// C-MATCH-09
assert C_MATCH_09 {
  all r: Report, m: r.men |
    (some m.secondYellow implies
      (m.sentOff = m.secondYellow and some m.yellow and m.secondYellow > min[m.yellow]))
}

// C-MATCH-10
assert C_MATCH_10 { all r: Report, m: r.men | #(m.yellow) <= 1 }

// C-MATCH-27
assert C_MATCH_27 {
  all r: Report, g: r.goals |
    (g.own = Yes implies
      (g.gaining != g.conceding and g.defender = g.conceding and g.penalty = No))
}

check C_MATCH_09 for 2 Side, 4 Man, 1 Goal, 1 Report, 4 Int, 1 Bool
check C_MATCH_10 for 2 Side, 4 Man, 1 Goal, 1 Report, 4 Int, 1 Bool
check C_MATCH_27 for 2 Side, 2 Man, 1 Goal, 1 Report, 2 Int, 2 Bool

run sanity { } for 2 Side, 3 Man, 1 Goal, 1 Report, 4 Int, 1 Bool
run withOwnGoal { some r: Report, g: r.goals | g.own = Yes } for 2 Side, 2 Man, 2 Goal, 1 Report, 2 Int, 2 Bool
