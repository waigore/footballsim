module match_phase_sendoff_return

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig SentOff {
  returned: one Bool
}

// C-PHASE-06
assert C_PHASE_06 { all s: SentOff | s.returned = No }

check C_PHASE_06 for 2 SentOff
