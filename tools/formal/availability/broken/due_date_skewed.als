module availability_broken_due_date_skewed

// Broken variant: a tick may reach an injury's return date without making the
// player available again. The model must produce a counterexample for
// C-AVAIL-13, or the negative proof is weaker than the code.

sig Absence {}

sig Heal {
  afterTick: set Absence,
  dueReached: set Absence
}

fact someReachedSurvivor { some h: Heal | some (h.dueReached & h.afterTick) }

// C-AVAIL-13
assert C_AVAIL_13 { all h: Heal | no (h.dueReached & h.afterTick) }

check C_AVAIL_13 for 3 Absence, 2 Heal
