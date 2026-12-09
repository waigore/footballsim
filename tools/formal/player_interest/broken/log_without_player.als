module player_interest_log_without_player

// The plant: a retirement log row names a player that was never deleted, so the
// assert fails and the solver finds the counterexample.

sig Player {}

sig Log {
  player: lone Player
}

one sig Logs {
  rows: set Log
}

// C-PINT-07
assert C_PINT_07 {
  all f: Logs.rows | some f.player
}

check C_PINT_07 for 3 Player, 3 Log
