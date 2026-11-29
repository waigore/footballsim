module season_geometry_broken_membership_count

// Broken variant: the membership-count fact is removed, so an active league may
// hold a different set of clubs than it declares. The model must produce a
// counterexample for C-GEOM-01, or the negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}

sig League {
  active: one Bool,
  members: set Club,
  designed: set Club
}

fact someActive { some l: League | l.active = True }

fact someDrift { some l: League | l.active = True and l.members != l.designed }

// C-GEOM-01
assert C_GEOM_01 { all l: League | l.active = True implies l.members = l.designed }

check C_GEOM_01 for 2 Club, 2 League
