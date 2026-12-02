module lineup_broken_overfilled_shirts

// Broken variant: the eleven-shirt ceiling is removed, so a pick may fill more
// shirts than the board holds. The model must produce a counterexample for
// C-LINEUP-06, or the negative proof is weaker than the code.

sig Pick { filled: one Int }

fact overfilled { some k: Pick | k.filled > 11 }

// C-LINEUP-06
assert C_LINEUP_06 { all k: Pick | k.filled >= 0 and k.filled <= 11 }

check C_LINEUP_06 for 2 Pick
