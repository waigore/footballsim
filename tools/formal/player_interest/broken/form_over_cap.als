module player_interest_form_over_cap

// The plant: a player's form grows past five rows because the cap fact is
// dropped, so the assert fails.

sig Player {}
sig Fixture {}

sig Form {
  player: one Player,
  fixture: one Fixture
}

one sig Forms {
  rows: set Form
}

// C-PINT-06
assert C_PINT_06 {
  all p: Player | #(Forms.rows.player.p) <= 5
}

check C_PINT_06 for 3 Player, 8 Form, 8 Fixture
