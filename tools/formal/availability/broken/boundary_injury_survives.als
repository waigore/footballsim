module availability_broken_boundary_injury_survives

// Broken variant: the boundary fact is removed, so an injury row may survive
// the season boundary. The model must produce a counterexample for C-AVAIL-05,
// or the negative proof is weaker than the code.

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

sig Discipline {}

sig Boundary {
  starting: set Absence,
  survivors: set Absence,
  remainingDiscipline: set Discipline
}

fact someSurvivor {
  some b: Boundary | some a: b.survivors | a.kind = Injury
}

// C-AVAIL-05
assert C_AVAIL_05 {
  all b: Boundary |
    b.survivors = { a: b.starting | a.kind = Suspension } and no b.remainingDiscipline
}

check C_AVAIL_05 for 3 Absence, 2 Competition, 2 Boundary, 1 Discipline
