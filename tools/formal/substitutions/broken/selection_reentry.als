module substitutions_broken_selection_reentry

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Candidate { appeared: one Bool }
sig Bench { chosen: one Candidate, offered: set Candidate }

fact someBench { some b: Bench | b.chosen.appeared = True and b.chosen in b.offered }

// C-SUB-08
assert C_SUB_08 { all b: Bench | b.chosen.appeared = False }

check C_SUB_08 for 2 Bench, 2 Candidate
