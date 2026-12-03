module availability_broken_heal_skips_same_month

// Broken variant: a heal tick may leave a stale injury behind, as the old code
// did when it skipped every same-month calendar advance. The model must produce
// a counterexample for C-AVAIL-12, or the negative proof is weaker than the code.

sig Absence {}

sig Heal {
  beforeTick: set Absence,
  afterTick: set Absence,
  stale: set Absence
}

fact someStale { some h: Heal | some h.stale }

// C-AVAIL-12
assert C_AVAIL_12 { all h: Heal | no h.stale }

check C_AVAIL_12 for 3 Absence, 2 Heal
