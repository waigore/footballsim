module substitutions_broken_reserve_spent

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Team {
  ordinary_reserve_spent: one Bool
}

fact spent {
  some t: Team | t.ordinary_reserve_spent = True
}

// C-SUB-14
assert C_SUB_14 {
  all t: Team | t.ordinary_reserve_spent = False
}

check C_SUB_14 for 3 Team
