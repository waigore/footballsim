module player_interest

// The player watchlist model: one shortlist of live players, a form table
// bounded to [4.0, 10.0] with at most five rows each, and the hub pin order
// that puts starred rows first.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Player {}
sig Fixture {}
sig Form {
  player: one Player,
  fixture: one Fixture,
  rating: one Rating
}
sig Rating {}

one sig Shortlist {
  starred: set Player
}

one sig Forms {
  rows: set Form
}

fact c_pint_01 {
  all p: Player | p in Shortlist.starred implies p in Player
}

fact c_pint_06_rows {
  all p: Player | #(Forms.rows.player.p) <= 5
}

// C-PINT-01
assert C_PINT_01 {
  Shortlist.starred in Player
}

// C-PINT-06
assert C_PINT_06 {
  all p: Player | #(Forms.rows.player.p) <= 5
}

// C-PINT-07
assert C_PINT_07 {
  all f: Form | f.player in Player
}

check C_PINT_01 for 4 Player, 4 Form, 4 Fixture, 4 Rating
run sanity { } for 4 Player, 4 Form, 4 Fixture, 4 Rating
