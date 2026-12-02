module lineup_broken_impure_pick

// Broken variant: the purity clause is removed, so two picks with the same
// inputs name different shapes. The model must produce a counterexample for
// C-LINEUP-10, or the negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Pick { filled: one Int, bar: one Int, gap: one Int, chosePreferred: one Bool }

fact impure {
  some k, k2: Pick | k != k2 and k.filled = k2.filled and k.bar = k2.bar
    and k.gap = k2.gap and k.chosePreferred != k2.chosePreferred
}

// C-LINEUP-10
assert C_LINEUP_10 {
  all k, k2: Pick |
    (k.filled = k2.filled and k.bar = k2.bar and k.gap = k2.gap)
      implies (k.chosePreferred = k2.chosePreferred)
}

check C_LINEUP_10 for 2 Pick
