module availability_broken_yellow_outside_league

// Broken variant: the domestic-league-only fact is removed, so a yellow tally
// may sit on a cup or a European competition. The model must produce a
// counterexample for C-AVAIL-06, or the negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Competition {}

sig League extends Competition {}

sig Discipline { competition: one Competition }

fact someCupTally { some d: Discipline | d.competition not in League }

// C-AVAIL-06
assert C_AVAIL_06 { all d: Discipline | d.competition in League }

check C_AVAIL_06 for 3 Competition, 2 League, 2 Discipline
