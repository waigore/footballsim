module lineup_broken_ineligible_fielded

// Broken variant: the eligibility fact is removed, so the XI may field a player
// who is not eligible for the competition. The model must produce a
// counterexample for C-LINEUP-01, or the negative proof is weaker than the code.

sig Player { eligible: one Bool }

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Lineup { fielded: set Player }

fact someIneligible { some p: Player | p.eligible = False }

// C-LINEUP-01
assert C_LINEUP_01 { all l: Lineup, p: l.fielded | p.eligible = True }

check C_LINEUP_01 for 4 Player, 1 Lineup
