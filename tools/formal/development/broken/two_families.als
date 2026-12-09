module development_two_families

// Broken variant: the one-family fact is dropped, so a sub-stat can belong to
// two families. The peak and grade bands stay.

enum Role { Keeper, Outfield }

abstract sig Family {}
one sig Pace extends Family {}
one sig Finish extends Family {}
one sig Pass extends Family {}
one sig Defend extends Family {}
one sig Gloves extends Family {}

sig SubKey { family: set Family }

sig Player {
  role: one Role,
  peak: one Int
}

sig Club {
  facilities: one Int,
  coaching: one Int,
  mentoring: one Int
}

fact bands {
  all p: Player | p.role = Keeper implies (p.peak >= 25 and p.peak <= 35)
  all p: Player | p.role = Outfield implies (p.peak >= 23 and p.peak <= 33)
  all c: Club | c.facilities >= 1 and c.facilities <= 5
  all c: Club | c.coaching >= 1 and c.coaching <= 5
  all c: Club | c.mentoring >= 1 and c.mentoring <= 5
}

// C-DEV-04
assert C_DEV_04 {
  all p: Player | p.role = Keeper implies (p.peak >= 25 and p.peak <= 35)
  all p: Player | p.role = Outfield implies (p.peak >= 23 and p.peak <= 33)
  all c: Club | c.facilities >= 1 and c.facilities <= 5
  all c: Club | c.coaching >= 1 and c.coaching <= 5
  all c: Club | c.mentoring >= 1 and c.mentoring <= 5
  all k: SubKey | one k.family
}

check C_DEV_04 for 3 Player, 3 Club, 3 SubKey, 8 Int
