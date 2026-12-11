module substitutions_broken_keeper_injury_window

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Injury {
  keeper: one Bool,
  replaced: one Bool,
  windows: one Int,
  changes: one Int
}

fact someInjury { some i: Injury | i.keeper = True and i.replaced = True and i.windows = 1 }

// C-SUB-04
assert C_SUB_04 {
  all i: Injury |
    (i.keeper = True and i.replaced = True) implies (i.windows = 0 and i.changes = 1)
}

check C_SUB_04 for 2 Injury
