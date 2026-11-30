module knockout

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

sig Taker {
  side: one Int,
  taken: one Int,
  keeper: one Bool
}

fact one_owner {
  all t: Tie | lone ({ f: t.legs | f.pens or f.extra_time })
}

fact decider_rule {
  all f: Fixture | (f.pens or f.extra_time) implies (f.leg = f.legs and f.aggregate_level)
}

fact extra_time_allowed {
  all f: Fixture | f.extra_time implies f.round_extra_time
}

fact pens_only_round {
  all f: Fixture | (f.pens and not f.extra_time) implies not f.round_extra_time
}

fact keeper_last {
  all t: Taker | t.keeper implies
    (all o: Taker | o.side = t.side and not o.keeper implies o.taken < t.taken)
}

// C-KO-01
assert C_KO_01 {
  all t: Tie | lone ({ f: t.legs | f.pens or f.extra_time })
}

// C-KO-02
assert C_KO_02 {
  all f: Fixture | (f.pens or f.extra_time) implies
    (f.leg = f.legs and f.aggregate_level and
     (f.extra_time implies f.round_extra_time) and
     ((f.pens and not f.extra_time) implies not f.round_extra_time))
}

// C-KO-04
assert C_KO_04 {
  all t: Taker | t.keeper implies
    (all o: Taker | o.side = t.side and not o.keeper implies o.taken < t.taken)
}

check C_KO_01 for 4 Fixture, 3 Tie, 4 Int, 2 Bool
check C_KO_02 for 4 Fixture, 3 Tie, 4 Int, 2 Bool
check C_KO_04 for 4 Taker, 4 Int
run sanity { some Fixture and some Taker } for 4 Fixture, 3 Tie, 4 Taker, 4 Int, 2 Bool