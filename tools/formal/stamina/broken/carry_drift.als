module stamina_carry_drift

open util/ordering[Condition]

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Condition {}

sig Carry {
  endReading: one Condition,
  carried: one Condition,
  dayRaised: one Bool,
  seasonReset: one Bool
}

// Broken: no fact ties the carried reading to the end reading, so it may drift.
fact carry_drifts {
  some c: Carry | c.dayRaised = No and c.seasonReset = No and c.carried != c.endReading
}

// C-STAM-06
assert C_STAM_06 {
  all c: Carry |
    c.dayRaised = No and c.seasonReset = No implies c.carried = c.endReading
  all c: Carry | c.seasonReset = Yes implies c.carried = last
}

check C_STAM_06 for 3 Carry, 8 Condition
