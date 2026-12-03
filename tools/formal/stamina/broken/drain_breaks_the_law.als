module stamina_drain_breaks_the_law

open util/ordering[Condition]

sig Condition {}

abstract sig Venue {}
one sig Home extends Venue {}
one sig Away extends Venue {}

sig Drain {
  venue: one Venue,
  drawn: one Condition,
  exertion: one Condition,
  rating: one Condition
}

// Broken: the venue may reverse the drain, so a home body loses as much or more.
fact venue_no_edge {
  some disj a, b: Drain |
    a.exertion = b.exertion and a.rating = b.rating and
    a.venue = Home and b.venue = Away and gte[a.drawn, b.drawn]
}

// C-STAM-04
assert C_STAM_04 {
  all disj a, b: Drain |
    a.exertion = b.exertion and a.rating = b.rating and
    a.venue = Home and b.venue = Away implies lt[a.drawn, b.drawn]
}

check C_STAM_04 for 3 Drain, 8 Condition
