module substitutions_broken_tired_roll_over_cap

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig TiredLegs {
  fired: one Bool,
  roll_over_cap: one Bool
}

fact someTired {
  some t: TiredLegs | t.fired = True and t.roll_over_cap = True
}

// C-SUB-12
assert C_SUB_12 {
  all t: TiredLegs |
    t.fired = True implies t.roll_over_cap = False
}

check C_SUB_12 for 2 TiredLegs
