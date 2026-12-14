module substitutions_broken_tired_too_early

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig TiredLegs {
  fired: one Bool,
  too_early: one Bool,
  gap_short: one Bool
}

fact someTired {
  some t: TiredLegs | t.fired = True and t.too_early = True and t.gap_short = False
}

// C-SUB-12
assert C_SUB_12 {
  all t: TiredLegs |
    t.fired = True implies (t.too_early = False and t.gap_short = False)
}

check C_SUB_12 for 2 TiredLegs
