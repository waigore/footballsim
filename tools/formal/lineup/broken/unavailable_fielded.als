module lineup_broken_unavailable_fielded

// Broken variant: the availability fact is removed, so the XI may field an
// unavailable player even when eleven players are fit. The model must produce a
// counterexample for C-LINEUP-02.

sig Player { eligible: one Bool, available: one Bool }

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Lineup { fielded: set Player }

fact elevenFit {
  #{ p: Player | p.eligible = True and p.available = True } >= 11
}

// C-LINEUP-02
assert C_LINEUP_02 {
  all l: Lineup, p: l.fielded |
    (p.available = True) or
    (#{ q: Player | q.eligible = True and q.available = True } < 11)
}

check C_LINEUP_02 for 14 Player, 1 Lineup
