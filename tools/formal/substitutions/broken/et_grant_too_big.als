module substitutions_et_grant_too_big

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Team {
  extra_time: one Bool,
  et_granted: one Int,
  et_allowed: one Bool
}

// C-SUB-05
assert C_SUB_05 {
  all t: Team |
    t.et_granted = 1 implies (t.extra_time = True and t.et_allowed = True)
}

check C_SUB_05 for 3 Team
