module development_sub_over_ceiling

// Broken variant: the ceiling fact is dropped, so an upward tick can pass the
// stored sub_ceiling. The bounds and frozen-glove facts stay.

enum Role { Keeper, Outfield }

abstract sig Family {}
one sig Pace extends Family {}
one sig Finish extends Family {}
one sig Pass extends Family {}
one sig Defend extends Family {}
one sig Gloves extends Family {}

sig SubKey { family: one Family }

sig Player {
  role: one Role,
  subs: SubKey -> one Int,
  ceiling: SubKey -> one Int
}

sig Change {
  player: one Player,
  key: one SubKey,
  preVal: one Int,
  postVal: one Int
}

fact bounds {
  all p: Player, k: SubKey | p.subs[k] >= 1 and p.subs[k] <= 99
}

fact gloves {
  all c: Change |
    (c.player.role = Outfield and c.key.family = Gloves) implies c.postVal = c.preVal
}

// C-DEV-02
assert C_DEV_02 {
  all p: Player, k: SubKey | p.subs[k] >= 1 and p.subs[k] <= 99
  all c: Change |
    (c.player.role = Outfield and c.key.family = Gloves) implies c.postVal = c.preVal
  all c: Change | c.postVal > c.preVal implies c.postVal <= c.player.ceiling[c.key]
}

check C_DEV_02 for 3 Player, 3 SubKey, 3 Change, 8 Int
