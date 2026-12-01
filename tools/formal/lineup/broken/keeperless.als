module lineup_broken_keeperless

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Player {
  eligible: one Bool,
  available: one Bool,
  keeper: one Bool,
  def: one Int,
  phy: one Int,
  ovr: one Int,
  number: one Int
}

sig Lineup {
  fielded: set Player,
  glove: lone Player
}

pred better[a, b: Player] {
  a.def > b.def or
  (a.def = b.def and
    (a.phy > b.phy or
      (a.phy = b.phy and
        (a.ovr > b.ovr or (a.ovr = b.ovr and a.number < b.number)))))
}

// C-LINEUP-03
assert C_LINEUP_03 {
  all l: Lineup |
    (no p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (one l.glove and l.glove in l.fielded and l.glove.keeper = False and
        (all q: l.fielded | q.keeper = False implies (q = l.glove or not better[q, l.glove])))
}

check C_LINEUP_03 for 6 Player, 2 Lineup
