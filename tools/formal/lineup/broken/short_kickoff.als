module lineup_broken_short_kickoff

// Broken variant: the seven-body floor is removed, so a side may kick off with
// six. The model must produce a counterexample for C-LINEUP-05, or the negative
// proof is weaker than the code.

sig Player {}

sig Lineup { fielded: set Player }

// C-LINEUP-05
assert C_LINEUP_05 { all l: Lineup | #l.fielded = 0 or #l.fielded >= 7 }

check C_LINEUP_05 for 6 Player, 1 Lineup
