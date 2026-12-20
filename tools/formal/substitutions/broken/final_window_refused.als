module substitutions_broken_final_window_refused

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Team {
  final_window_refused: one Bool
}

fact refused {
  some t: Team | t.final_window_refused = True
}

// C-SUB-03
assert C_SUB_03 {
  all t: Team | t.final_window_refused = False
}

check C_SUB_03 for 3 Team
