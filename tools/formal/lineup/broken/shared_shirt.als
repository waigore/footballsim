module lineup_broken_shared_shirt

// Broken variant: nothing ties the filled count to the seated count, so two
// starters may share one shirt. The model must produce a counterexample for
// C-LINEUP-07, or the negative proof is weaker than the code.

sig Pick { filled: one Int, seats: one Int }

fact shared { some k: Pick | k.filled != k.seats }

// C-LINEUP-07
assert C_LINEUP_07 { all k: Pick | k.filled = k.seats }

check C_LINEUP_07 for 2 Pick
