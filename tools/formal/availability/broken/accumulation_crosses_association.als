module availability_broken_accumulation_crosses_association

// Broken variant: the association fact is removed, so an accumulation ban may
// sit in another association. The model must produce a counterexample for
// C-AVAIL-11, or the negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Assoc {}

sig Class {}
one sig LeagueClass extends Class {}

sig Club { assoc: one Assoc, plays: set Class }

sig Ban {
  class: one Class,
  assoc: one Assoc,
  accumulation: one Bool,
  owner: one Club,
  pending: one Bool
}

fact somePending { some b: Ban | b.pending = True and b.accumulation = True }
fact crosses {
  some b: Ban | b.pending = True and b.accumulation = True and b.assoc != b.owner.assoc
}

// C-AVAIL-11
assert C_AVAIL_11 {
  all b: Ban | b.pending = True and b.accumulation = True implies b.assoc = b.owner.assoc
}

check C_AVAIL_11 for 3 Ban, 2 Club, 2 Assoc, 2 Class, 2 Bool
