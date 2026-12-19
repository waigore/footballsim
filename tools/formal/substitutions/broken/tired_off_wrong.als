module substitutions_broken_tired_off_wrong

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig TiredLegs {
  fired: one Bool,
  off_ok: one Bool,
  below_floor: one Bool
}

fact someTired {
  some t: TiredLegs | t.fired = True and t.off_ok = False and t.below_floor = False
}

// C-SUB-11
assert C_SUB_11 {
  all t: TiredLegs |
    t.fired = True implies (t.off_ok = True and t.below_floor = False)
}

check C_SUB_11 for 2 TiredLegs
