module availability_broken_injury_scoped

// Broken variant: the body-wide injury fact is removed, so an injury may be
// scoped to one competition. The model must produce a counterexample for
// C-AVAIL-02, or the negative proof is weaker than the code.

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

fact someScoped { some a: Absence | a.kind = Injury and one a.competition }

// C-AVAIL-02
assert C_AVAIL_02 { all a: Absence | a.kind = Injury implies no a.competition }

check C_AVAIL_02 for 3 Absence, 2 Competition
