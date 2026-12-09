module development_double_promotion

// Broken variant: the at-most-once fact is dropped, so one player can be
// promoted twice. The academy-to-senior step and the contract and registration
// writes stay.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

enum Roster { Academy, Senior }

sig Player { roster: one Roster }

sig Promotion {
  player: one Player,
  preRoster: one Roster,
  postRoster: one Roster,
  contract: one Bool,
  registration: one Bool
}

fact step {
  all pr: Promotion |
    pr.preRoster = Academy and pr.postRoster = Senior and
    pr.contract = True and pr.registration = True
}

// C-DEV-06
assert C_DEV_06 {
  all pr: Promotion |
    pr.preRoster = Academy and pr.postRoster = Senior and
    pr.contract = True and pr.registration = True
  all p: Player | lone pr: Promotion | pr.player = p
}

check C_DEV_06 for 3 Promotion, 2 Player
