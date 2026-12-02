module lineup_broken_forced_switch

// Broken variant: the stubbornness bar is removed, so a side switches away from
// its preferred shape even when the gap does not clear it. The model must
// produce a counterexample for C-LINEUP-09, or the negative proof is weaker
// than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Pick { bar: one Int, gap: one Int, chosePreferred: one Bool }

fact forced { some k: Pick | k.chosePreferred = True and k.gap > k.bar }

// C-LINEUP-09
assert C_LINEUP_09 {
  all k: Pick | k.chosePreferred = True implies k.gap <= k.bar
}

check C_LINEUP_09 for 2 Pick
