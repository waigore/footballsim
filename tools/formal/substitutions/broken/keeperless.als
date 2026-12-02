module substitutions_broken_keeperless

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Team {
  keeper_on: one Bool
}

// C-SUB-06
assert C_SUB_06 {
  all t: Team | t.keeper_on = True
}

check C_SUB_06 for 3 Team
