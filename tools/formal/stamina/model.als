module stamina

open util/ordering[Condition]

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

// A body's condition is one atom on a total order from empty to full. Ordering
// keeps "falls", "rises" and "fresher" decidable without integer arithmetic.
sig Condition {}

// The lowest reading a body may hold: two atoms up from empty, about a quarter.
fun floor: Condition { first.next.next }

abstract sig Phase {}
one sig Play extends Phase {}
one sig HalfTime extends Phase {}
one sig ExtraBreak extends Phase {}

// One match tick: the reading before and after, and the phase it happened in.
sig Tick {
  beforeTick: one Condition,
  afterTick: one Condition,
  phase: one Phase
}

// C-STAM-01: every reading stays on the floor-to-full band.
fact bounds_law {
  all t: Tick | gte[t.beforeTick, floor] and gte[t.afterTick, floor]
}

// C-STAM-03: inside play the reading never rises; a break tops up by at most
// two atoms (the 0.06 and 0.03 caps) and never drops.
fact tick_law {
  all t: Tick | t.phase = Play implies lte[t.afterTick, t.beforeTick]
  all t: Tick | t.phase = HalfTime implies rise_capped[t.beforeTick, t.afterTick]
  all t: Tick | t.phase = ExtraBreak implies rise_capped[t.beforeTick, t.afterTick]
}

pred rise_capped[b, a: Condition] {
  a = b or a = b.next or a = b.next.next
}

abstract sig Venue {}
one sig Home extends Venue {}
one sig Away extends Venue {}
one sig Neutral extends Venue {}

// One drain: the sides share an exertion and a rating, so the venue alone splits
// the loss. Home loses strictly less than Away; Neutral sits at the plain rate.
sig Drain {
  venue: one Venue,
  drawn: one Condition,
  exertion: one Condition,
  rating: one Condition
}

fact drain_law {
  all disj a, b: Drain |
    a.exertion = b.exertion and a.rating = b.rating and
    a.venue = Home and b.venue = Away implies lt[a.drawn, b.drawn]
  all d: Drain | d.venue = Neutral implies d.drawn = d.exertion
}

// C-STAM-06: the carried condition is the end reading; only a day tick raises
// it, and a season reset lands on full.
sig Carry {
  endReading: one Condition,
  carried: one Condition,
  dayRaised: one Bool,
  seasonReset: one Bool
}

fact carry_law {
  all c: Carry |
    c.dayRaised = No and c.seasonReset = No implies c.carried = c.endReading
  all c: Carry | c.seasonReset = Yes implies c.carried = last
  all c: Carry | c.dayRaised = Yes implies gte[c.carried, c.endReading]
}

// C-STAM-07: of two bodies offered for a place, the fresher one wins a tie on
// overall, and a below-floor body only starts when the side is short.
sig Candidate {
  condition: one Condition,
  overall: one Condition
}

sig Choice {
  picked: one Candidate,
  passed: lone Candidate,
  short: one Bool
}

fact select_law {
  all ch: Choice | some ch.passed implies
    not (gt[ch.passed.condition, ch.picked.condition] and
         gte[ch.passed.overall, ch.picked.overall])
  all ch: Choice | ch.short = No implies gte[ch.picked.condition, floor]
}

// C-STAM-08: the auto path lands on the reading the watched law reaches.
sig AutoPath {
  startReading: one Condition,
  watched: one Condition,
  auto: one Condition
}

fact law_law {
  all a: AutoPath | a.auto = a.watched
}

// C-STAM-01
assert C_STAM_01 {
  all t: Tick | gte[t.beforeTick, floor] and gte[t.afterTick, floor]
}

// C-STAM-03
assert C_STAM_03 {
  all t: Tick | t.phase = Play implies lte[t.afterTick, t.beforeTick]
  all t: Tick | t.phase = HalfTime implies rise_capped[t.beforeTick, t.afterTick]
  all t: Tick | t.phase = ExtraBreak implies rise_capped[t.beforeTick, t.afterTick]
}

// C-STAM-04
assert C_STAM_04 {
  all disj a, b: Drain |
    a.exertion = b.exertion and a.rating = b.rating and
    a.venue = Home and b.venue = Away implies lt[a.drawn, b.drawn]
  all d: Drain | d.venue = Neutral implies d.drawn = d.exertion
}

// C-STAM-06
assert C_STAM_06 {
  all c: Carry |
    c.dayRaised = No and c.seasonReset = No implies c.carried = c.endReading
  all c: Carry | c.seasonReset = Yes implies c.carried = last
}

// C-STAM-07
assert C_STAM_07 {
  all ch: Choice | some ch.passed implies
    not (gt[ch.passed.condition, ch.picked.condition] and
         gte[ch.passed.overall, ch.picked.overall])
  all ch: Choice | ch.short = No implies gte[ch.picked.condition, floor]
}

// C-STAM-08
assert C_STAM_08 {
  all a: AutoPath | a.auto = a.watched
}

check C_STAM_01 for 3 Tick, 8 Condition, 3 Phase, 3 Venue, 2 Bool,
  0 Drain, 0 Carry, 0 Candidate, 0 Choice, 0 AutoPath
check C_STAM_03 for 3 Tick, 8 Condition, 3 Phase, 3 Venue, 2 Bool,
  0 Drain, 0 Carry, 0 Candidate, 0 Choice, 0 AutoPath
check C_STAM_04 for 3 Drain, 8 Condition, 3 Venue, 3 Phase, 2 Bool,
  0 Tick, 0 Carry, 0 Candidate, 0 Choice, 0 AutoPath
check C_STAM_06 for 3 Carry, 8 Condition, 3 Venue, 3 Phase, 2 Bool,
  0 Tick, 0 Drain, 0 Candidate, 0 Choice, 0 AutoPath
check C_STAM_07 for 3 Choice, 4 Candidate, 8 Condition, 3 Venue, 3 Phase, 2 Bool,
  0 Tick, 0 Drain, 0 Carry, 0 AutoPath
check C_STAM_08 for 3 AutoPath, 8 Condition, 3 Venue, 3 Phase, 2 Bool,
  0 Tick, 0 Drain, 0 Carry, 0 Candidate, 0 Choice

run sanity {
  some t: Tick | t.phase = Play and lt[t.afterTick, t.beforeTick]
  some t: Tick | t.phase = HalfTime and gt[t.afterTick, t.beforeTick]
  some ch: Choice | gte[ch.picked.condition, floor] and ch.short = No
} for 4 Tick, 8 Condition, 3 Choice, 4 Candidate, 3 Venue, 3 Phase, 2 Bool,
  0 Drain, 0 Carry, 0 AutoPath
