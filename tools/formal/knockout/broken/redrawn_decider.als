module knockout_redrawn_decider

sig Club {}

sig Fixture {
  leg: one Int,
  legs: one Int,
  round_extra_time: one Bool,
  aggregate_level: one Bool,
  pens: one Bool,
  extra_time: one Bool
}

sig Tie {
  legs: set Fixture
}

fact redrawn {
  some t: Tie | #({ f: t.legs | f.pens or f.extra_time }) = 2
}

// C-KO-01
assert C_KO_01 {
  all t: Tie | lone ({ f: t.legs | f.pens or f.extra_time })
}

check C_KO_01 for 4 Fixture, 3 Tie, 4 Int, 2 Bool