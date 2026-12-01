module knockout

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

sig Taker {
  side: one Int,
  taken: one Int,
  keeper: one Flag
}

fact one_owner {
  all t: Tie | lone ({ f: t.legs | f.pens = Yes or f.extra_time = Yes })
}

fact decider_rule {
  all f: Fixture | (f.pens = Yes or f.extra_time = Yes) implies
    (f.leg = f.legs and f.aggregate_level = Yes)
}

fact extra_time_allowed {
  all f: Fixture | f.extra_time = Yes implies f.round_extra_time = Yes
}

fact pens_only_round {
  all f: Fixture | (f.pens = Yes and f.extra_time = No) implies f.round_extra_time = No
}

fact keeper_last {
  all t: Taker | t.keeper = Yes implies
    (all o: Taker | o.side = t.side and o.keeper = No implies o.taken < t.taken)
}

// C-KO-01
assert C_KO_01 {
  all t: Tie | lone ({ f: t.legs | f.pens = Yes or f.extra_time = Yes })
}

// C-KO-02
assert C_KO_02 {
  all f: Fixture | (f.pens = Yes or f.extra_time = Yes) implies
    (f.leg = f.legs and f.aggregate_level = Yes and
     (f.extra_time = Yes implies f.round_extra_time = Yes) and
     ((f.pens = Yes and f.extra_time = No) implies f.round_extra_time = No))
}

// C-KO-04
assert C_KO_04 {
  all t: Taker | t.keeper = Yes implies
    (all o: Taker | o.side = t.side and o.keeper = No implies o.taken < t.taken)
}

check C_KO_01 for 4 Fixture, 3 Tie, 4 Taker, 4 Int, 2 Flag
check C_KO_02 for 4 Fixture, 3 Tie, 4 Taker, 4 Int, 2 Flag
check C_KO_04 for 4 Fixture, 3 Tie, 4 Taker, 4 Int, 2 Flag
run sanity { some Fixture and some Taker } for 4 Fixture, 3 Tie, 4 Taker, 4 Int, 2 Flag