module knockout_redrawn_decider

abstract sig Flag {}
one sig Yes extends Flag {}
one sig No extends Flag {}

sig Fixture {
  leg: one Int,
  legs: one Int,
  round_extra_time: one Flag,
  aggregate_level: one Flag,
  pens: one Flag,
  extra_time: one Flag
}

sig Tie {
  legs: set Fixture
}

fact redrawn {
  some t: Tie | #({ f: t.legs | f.pens = Yes or f.extra_time = Yes }) = 2
}

// C-KO-01
assert C_KO_01 {
  all t: Tie | lone ({ f: t.legs | f.pens = Yes or f.extra_time = Yes })
}

check C_KO_01 for 4 Fixture, 3 Tie, 4 Int, 2 Flag