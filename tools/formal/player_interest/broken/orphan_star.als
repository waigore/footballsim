module player_interest_orphan_star

// The plant: a starred id names no live player. The shortlist is a bare id set
// with no link back to Player, so the assert fails and the solver finds a
// counterexample.

sig Player {}
sig OrphanId {}

one sig Shortlist {
  starred: set Player + set OrphanId
}

// C-PINT-01
assert C_PINT_01 {
  Shortlist.starred in Player
}

check C_PINT_01 for 3 Player, 3 OrphanId
