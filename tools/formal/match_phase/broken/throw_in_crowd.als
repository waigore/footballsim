module match_phase_throw_in_crowd

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Team {}

// The stand-off is missing, so an opponent may stand inside the 2 m ring or
// the ring may pull an outside opponent in.
sig ThrowInStandoff {
  inside: one Bool,
  pulledIn: one Bool
}

// C-PHASE-14
assert C_PHASE_14 { all t: ThrowInStandoff | t.inside = No and t.pulledIn = No }

check C_PHASE_14 for 1 ThrowInStandoff, 3 Team
