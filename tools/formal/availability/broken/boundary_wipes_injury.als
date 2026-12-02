module availability_broken_boundary_wipes_injury

// Broken variant: the boundary fact is gone, so an open injury row may be
// dropped at the season boundary. The model must produce a counterexample for
// C-AVAIL-05, or the negative proof is weaker than the code.

abstract sig Kind {}
one sig Injury extends Kind {}
one sig Suspension extends Kind {}

sig Absence { kind: one Kind }

sig Discipline {}

sig Boundary {
  starting: set Absence,
  survivors: set Absence,
  remainingDiscipline: set Discipline
}

fact someWipedInjury {
  some b: Boundary | some a: b.starting | a.kind = Injury and a not in b.survivors
}

// C-AVAIL-05
assert C_AVAIL_05 {
  all b: Boundary |
    b.survivors = b.starting and no b.remainingDiscipline
}

check C_AVAIL_05 for 3 Absence, 2 Boundary, 1 Discipline
