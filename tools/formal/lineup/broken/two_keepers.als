module lineup_broken_two_keepers

// Broken variant: the one-keeper fact is removed, so the XI may hold two
// keepers when a keeper is fit. The model must produce a counterexample for
// C-LINEUP-03.

sig Player { eligible: one Bool, available: one Bool, keeper: one Bool }

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Lineup { fielded: set Player }

fact hasFitKeeper {
  some p: Player | p.keeper = True and p.eligible = True and p.available = True
}

// C-LINEUP-03
assert C_LINEUP_03 {
  all l: Lineup |
    (some p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (#{ p: l.fielded | p.keeper = True } = 1)
}

check C_LINEUP_03 for 6 Player, 2 Lineup
