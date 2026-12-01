module availability_broken_ban_print_mismatch

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}
abstract sig Class {}
one sig LeagueClass extends Class {}
one sig CupClass extends Class {}
sig Assoc {}
sig Club { assoc: one Assoc, plays: set Class }
sig Ban {
  class: one Class,
  printed: one Class,
  assoc: one Assoc,
  count: one Int,
  accumulation: one Bool,
  owner: one Club,
  pending: one Bool
}

fact somePending { some b: Ban | b.pending = True }
fact somePlay { some c: Club | some c.plays }
fact bad { some b: Ban | b.pending = True and b.printed not in b.owner.plays }

assert C_AVAIL_10 { all b: Ban | b.pending = True implies b.printed in b.owner.plays }

check C_AVAIL_10 for 3 Ban, 2 Club, 2 Class, 2 Bool, 2 Assoc, 4 Int
