module availability_broken_ban_stranded

// Broken variant: the served-ban fact is removed, so a pending ban may name a
// kind of football its club does not play. The model must produce a
// counterexample for C-AVAIL-08, or the negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Class {}
one sig LeagueClass extends Class {}

sig Club { plays: set Class }

sig Ban {
  class: one Class,
  owner: one Club,
  pending: one Bool
}

fact somePending { some b: Ban | b.pending = True }
fact stranded { some b: Ban | b.pending = True and b.class not in b.owner.plays }

// C-AVAIL-08
assert C_AVAIL_08 { all b: Ban | b.pending = True implies b.class in b.owner.plays }

check C_AVAIL_08 for 3 Ban, 2 Club, 2 Class, 2 Bool
