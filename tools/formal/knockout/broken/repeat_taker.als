module knockout_repeat_taker

abstract sig Flag {}
one sig Yes extends Flag {}
one sig No extends Flag {}

sig Taker {
  side: one Int,
  taken: one Int,
  keeper: one Flag
}

fact repeat {
  some k, o: Taker |
    k.side = o.side and k.keeper = Yes and o.keeper = No and o.taken < k.taken
}

// C-KO-04
assert C_KO_04 {
  all t: Taker | t.keeper = Yes implies
    (all o: Taker | o.side = t.side and o.keeper = No implies o.taken < t.taken)
}

check C_KO_04 for 4 Taker, 4 Int, 2 Flag