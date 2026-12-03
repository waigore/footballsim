module match_report_broken_own_goal_by_gaining_side

// Broken variant: an own-goal tag is allowed to name a man from the side that
// gained the goal, so the report credits the wrong club. The model must produce
// a counterexample for C-MATCH-27.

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

fact match27 {
  all r: Report, g: r.goals |
    (g.own = Yes implies
      (g.gaining != g.conceding and g.defender = g.gaining and g.penalty = No))
}

assert C_MATCH_27 {
  all r: Report, g: r.goals |
    (g.own = Yes implies
      (g.gaining != g.conceding and g.defender = g.conceding and g.penalty = No))
}

check C_MATCH_27 for 2 Side, 2 Man, 1 Goal, 1 Report, 2 Int, 2 Bool
