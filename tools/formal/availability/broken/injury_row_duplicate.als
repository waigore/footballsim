module availability_broken_injury_row_duplicate

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig InjuryRow {
  days_in_span: one Bool,
  rate_in_span: one Bool,
  one_row: one Bool,
  deterministic: one Bool
}

fact someDuplicate { some r: InjuryRow | r.one_row = False }

// C-AVAIL-14
assert C_AVAIL_14 {
  all r: InjuryRow |
    r.days_in_span = True and r.rate_in_span = True and
    r.one_row = True and r.deterministic = True
}

check C_AVAIL_14 for 2 InjuryRow
