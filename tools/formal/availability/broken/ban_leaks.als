module availability_broken_ban_leaks

// Broken variant: the ban-scope fact is removed, so a suspension may name no
// competition and leak everywhere. The model must produce a counterexample for
// C-AVAIL-01, or the negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Kind {}
one sig Injury extends Kind {}
one sig Suspension extends Kind {}

sig Competition {}

sig Absence {
  kind: one Kind,
  competition: lone Competition,
  pending: one Bool
}

fact someLeak { some a: Absence | a.kind = Suspension and no a.competition }

// C-AVAIL-01
assert C_AVAIL_01 { all a: Absence | a.kind = Suspension implies (one a.competition) }

check C_AVAIL_01 for 3 Absence, 2 Competition
