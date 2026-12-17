module substitutions_broken_unavailable_bench_sub

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Team {
  bench_out: one Int,
  entry_out: one Bool,
  players_on: one Int,
  bench_named: one Int
}

fact bad { some t: Team | t.bench_out > 0 }

assert C_SUB_13 {
  all t: Team |
    t.bench_out = 0 and t.entry_out = False and
    ((t.players_on >= 7 and t.players_on < 11) implies t.bench_named = 0)
}

check C_SUB_13 for 3 Team
