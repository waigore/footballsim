module availability_broken_ban_count_zero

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
fact bad { some b: Ban | b.pending = True and b.count = 0 }

assert C_AVAIL_09 {
  all b: Ban | b.pending = True implies b.count > 0
  all b1, b2: Ban |
    b1 != b2 and b1.pending = True and b2.pending = True and b1.owner = b2.owner
    implies b1.class != b2.class
}

check C_AVAIL_09 for 3 Ban, 2 Club, 2 Class, 2 Bool, 2 Assoc, 4 Int
