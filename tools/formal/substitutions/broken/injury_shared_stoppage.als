module substitutions_broken_injury_shared_stoppage

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Injury {
  replaced: one Bool,
  open_play: one Bool,
  token_advanced: one Bool
}

fact someInjury { some i: Injury | i.replaced = True and i.open_play = True and i.token_advanced = False }

// C-SUB-04
assert C_SUB_04 {
  all i: Injury | (i.open_play = True and i.replaced = True) implies i.token_advanced = True
}

check C_SUB_04 for 2 Injury
