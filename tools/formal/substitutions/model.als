module substitutions

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Cover {}
one sig NoCover extends Cover {}
one sig StandIn extends Cover {}
one sig BenchKeeper extends Cover {}

sig Team {
  bench_named: one Int,
  named_cap: one Int,
  changes_made: one Int,
  change_limit: one Int,
  windows_used: one Int,
  window_limit: one Int,
  extra_time: one Bool,
  et_granted: one Int,
  et_allowed: one Bool,
  keeper_on: one Bool,
  cover_kind: one Cover,
  cover_changes: one Int,
  cover_windows: one Int
}

fact sub01 {
  all t: Team | t.bench_named <= t.named_cap
}

fact sub02 {
  all t: Team | t.changes_made <= t.change_limit
}

fact sub03 {
  all t: Team | t.windows_used <= t.window_limit
}

fact sub06 {
  all t: Team | t.keeper_on = True
}

fact sub07 {
  all t: Team |
    (t.cover_kind = StandIn implies (t.cover_changes = 0 and t.cover_windows = 0)) and
    (t.cover_kind = BenchKeeper implies (t.cover_changes = 1 and t.cover_windows = 0))
}

fact sub05 {
  all t: Team |
    t.et_granted >= 0 and t.et_granted <= 1 and
    (t.et_granted = 1 implies (t.extra_time = True and t.et_allowed = True))
}

// C-SUB-01
assert C_SUB_01 {
  all t: Team | t.bench_named <= t.named_cap
}

// C-SUB-02
assert C_SUB_02 {
  all t: Team | t.changes_made <= t.change_limit
}

// C-SUB-03
assert C_SUB_03 {
  all t: Team | t.windows_used <= t.window_limit
}

// C-SUB-04
assert C_SUB_04 {
  all t: Team | t.changes_made <= t.change_limit and t.windows_used <= t.window_limit
}

// C-SUB-05
assert C_SUB_05 {
  all t: Team |
    t.et_granted = 1 implies (t.extra_time = True and t.et_allowed = True)
}

// C-SUB-06
assert C_SUB_06 {
  all t: Team | t.keeper_on = True
}

// C-SUB-07
assert C_SUB_07 {
  all t: Team |
    (t.cover_kind = StandIn implies (t.cover_changes = 0 and t.cover_windows = 0)) and
    (t.cover_kind = BenchKeeper implies (t.cover_changes = 1 and t.cover_windows = 0))
}

check C_SUB_01 for 3 Team
check C_SUB_02 for 3 Team
check C_SUB_03 for 3 Team
check C_SUB_04 for 3 Team
check C_SUB_05 for 3 Team
check C_SUB_06 for 3 Team
check C_SUB_07 for 3 Team
run sanity { } for 3 Team
