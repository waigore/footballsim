module substitutions_broken_cover_spend

abstract sig Cover {}
one sig NoCover extends Cover {}
one sig StandIn extends Cover {}
one sig BenchKeeper extends Cover {}

sig Team {
  cover_kind: one Cover,
  cover_changes: one Int,
  cover_windows: one Int
}

// C-SUB-07
assert C_SUB_07 {
  all t: Team |
    (t.cover_kind = StandIn implies (t.cover_changes = 0 and t.cover_windows = 0)) and
    (t.cover_kind = BenchKeeper implies (t.cover_changes = 1 and t.cover_windows = 0))
}

check C_SUB_07 for 3 Team
