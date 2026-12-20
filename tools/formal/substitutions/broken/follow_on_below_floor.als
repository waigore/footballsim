module substitutions_broken_follow_on_below_floor

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Team {
  follow_on_below_floor: one Bool
}

fact below {
  some t: Team | t.follow_on_below_floor = True
}

// C-SUB-14
assert C_SUB_14 {
  all t: Team | t.follow_on_below_floor = False
}

check C_SUB_14 for 3 Team
