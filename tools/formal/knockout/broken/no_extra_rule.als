module knockout_broken_no_extra_rule

// Broken variant: the "a first leg never plays extra time, and extra time only
// when the round allows it" fact is removed, so a tie may play a period its
// round forbids. The model must produce a counterexample for C-KO-02.

enum LegRule { FirstLeg, LaterLeg }
enum DeciderKind { NoDecider, ExtraTime, Kicks }

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig RoundRule { mayPlayExtra: one Bool, legs: one Num }
sig Num {}
sig Club {}

sig Tie {
  rule: one RoundRule,
  leg: one LegRule,
  decider: one DeciderKind
}

fact someBadTie {
  some t: Tie | t.leg = FirstLeg and t.decider = ExtraTime
}

// C-KO-02
assert C_KO_02 {
  all t: Tie |
    (t.leg = FirstLeg implies t.decider != ExtraTime) and
    (t.decider = ExtraTime implies t.rule.mayPlayExtra = True)
}

check C_KO_02 for 3
