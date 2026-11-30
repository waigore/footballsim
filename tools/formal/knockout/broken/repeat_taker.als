module knockout_repeat_taker

sig Taker {
  side: one Int,
  taken: one Int,
  keeper: one Bool
}

fact repeat {
  some k, o: Taker | k.side = o.side and k.keeper and not o.keeper and k.taken < o.taken
}

// C-KO-04
assert C_KO_04 {
  all t: Taker | t.keeper implies
    (all o: Taker | o.side = t.side and not o.keeper implies o.taken < t.taken)
}

check C_KO_04 for 4 Taker, 4 Int