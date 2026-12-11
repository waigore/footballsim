module substitutions_broken_injury_short_with_bench

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Injury {
  same_group_empty: one Bool,
  unused_outfield: one Bool,
  replace_available: one Bool,
  played_short: one Bool
}

fact someInjury { some i: Injury | i.same_group_empty = True and i.unused_outfield = True and i.replace_available = True and i.played_short = True }

// C-SUB-04
assert C_SUB_04 {
  all i: Injury |
    (i.same_group_empty = True and i.unused_outfield = True and i.replace_available = True)
      implies i.played_short = False
}

check C_SUB_04 for 2 Injury
