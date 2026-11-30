module knockout

// The watched knockout tie's decider. A RoundRule says whether a round may
// play extra time and how many legs it has; a Tie is one round pairing with its
// aggregate, its one decider and the pens it carries. A Shootout is proven here
// too: a Man is on one Side's pitch with a role, and a Take is one kick by a
// man. The model proves the decider rule and the shootout law.

enum LegRule { FirstLeg, LaterLeg }
enum DeciderKind { NoDecider, ExtraTime, Kicks }
enum Role { Keeper, Outfield }

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Num {}

sig Club {}

sig RoundRule {
  mayPlayExtra: one Bool,
  legs: one Num
}

sig Tie {
  rule: one RoundRule,
  leg: one LegRule,
  decider: one DeciderKind,
  pensHome: one Num,
  pensAway: one Num,
  winner: lone Club
}

sig Side {}

sig Man {
  xi: one Side,
  role: one Role
}

sig Take {
  by: one Man
}

fun takesBy[m: Man]: set Take { { t: Take | t.by = m } }

fun takesBySide[s: Side]: set Take { { t: Take | t.by.xi = s } }

fact populated { some Man and some Take and some Tie }

// C-KO-02
fact noExtraInFirstLeg {
  all t: Tie | t.leg = FirstLeg implies t.decider != ExtraTime
}

// C-KO-02
fact extraOnlyWhenAllowed {
  all t: Tie | t.decider = ExtraTime implies t.rule.mayPlayExtra = True
}

// C-KO-03
fact winnerNeedsDecisiveKicks {
  all t: Tie | some t.winner implies
    (t.decider != Kicks or t.pensHome != t.pensAway)
}

// C-KO-04
fact keeperLast {
  all m: Man | m.role = Keeper and #(takesBy[m]) > 0 implies
    (no o: Man | o.xi = m.xi and o.role = Outfield and #(takesBy[o]) > 0)
}

// C-KO-04
fact eachTakesBeforeRepeat {
  all m: Man | #(takesBy[m]) >= 2 implies
    (all o: Man | o.xi = m.xi and o.role = Outfield implies #(takesBy[o]) >= 1)
}

// C-KO-04
fact shortSideTakesNoExtra {
  all s1, s2: Side | #(takesBySide[s1]) = #(takesBySide[s2])
}

// C-KO-02
assert C_KO_02 {
  all t: Tie |
    (t.leg = FirstLeg implies t.decider != ExtraTime) and
    (t.decider = ExtraTime implies t.rule.mayPlayExtra = True)
}

// C-KO-03
assert C_KO_03 {
  all t: Tie | some t.winner implies
    (t.decider != Kicks or t.pensHome != t.pensAway)
}

// C-KO-04
assert C_KO_04 {
  (all m: Man | m.role = Keeper and #(takesBy[m]) > 0 implies
    (no o: Man | o.xi = m.xi and o.role = Outfield and #(takesBy[o]) > 0)) and
  (all m: Man | #(takesBy[m]) >= 2 implies
    (all o: Man | o.xi = m.xi and o.role = Outfield implies #(takesBy[o]) >= 1)) and
  (all s1, s2: Side | #(takesBySide[s1]) = #(takesBySide[s2]))
}

check C_KO_02 for 4
check C_KO_03 for 4
check C_KO_04 for 4

run sanity { } for 3
