module lineup

// The XI composition facts: eligibility, availability, the keeper slot and the
// saved XI. A Player carries three bits the lineup reads: whether he is
// eligible for the competition, whether he is available (fit), and whether he
// is a keeper. A Lineup holds the XI the save keeps and the XI the paths field.

sig Player {
  eligible: one Bool,
  available: one Bool,
  keeper: one Bool,
  def: one Int,
  phy: one Int,
  ovr: one Int,
  number: one Int
}

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Lineup {
  saved: set Player,
  fielded: set Player,
  glove: lone Player,
  shapeInCatalogue: one Bool,
  preferredInCatalogue: one Bool
}

pred better[a, b: Player] {
  a.def > b.def or
  (a.def = b.def and
    (a.phy > b.phy or
      (a.phy = b.phy and
        (a.ovr > b.ovr or (a.ovr = b.ovr and a.number < b.number)))))
}

// The squad the picker may read: at least one player is fit and eligible.
fact someFit {
  some p: Player | p.eligible = True and p.available = True
}

// C-LINEUP-01
fact lineup01 {
  all l: Lineup, p: l.fielded | p.eligible = True
}

// C-LINEUP-02
fact lineup02 {
  all l: Lineup, p: l.fielded |
    (p.available = True) or
    (#{ q: Player | q.eligible = True and q.available = True } < 11)
}

// C-LINEUP-03
fact lineup03 {
  all l: Lineup |
    (some p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (#{ p: l.fielded | p.keeper = True } = 1)
}

// C-LINEUP-03, no fit keeper
fact lineup03b {
  all l: Lineup |
    (no p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (one l.glove and l.glove in l.fielded and l.glove.keeper = False and
        (all q: l.fielded | q.keeper = False implies (q = l.glove or not better[q, l.glove])))
}

// C-LINEUP-04
fact lineup04 {
  all l: Lineup | l.saved = l.fielded and #l.fielded <= 11
}

// C-LINEUP-05
fact lineup05 {
  all l: Lineup | #l.fielded = 0 or #l.fielded >= 7
}

// C-LINEUP-08
fact lineup08 {
  all l: Lineup | l.shapeInCatalogue = True and l.preferredInCatalogue = True
}

// C-LINEUP-01
assert C_LINEUP_01 {
  all l: Lineup, p: l.fielded | p.eligible = True
}

// C-LINEUP-02
assert C_LINEUP_02 {
  all l: Lineup, p: l.fielded |
    (p.available = True) or
    (#{ q: Player | q.eligible = True and q.available = True } < 11)
}

// C-LINEUP-03
assert C_LINEUP_03 {
  all l: Lineup |
    ((some p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (#{ p: l.fielded | p.keeper = True } = 1)) and
    ((no p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (one l.glove and l.glove in l.fielded and l.glove.keeper = False and
        (all q: l.fielded | q.keeper = False implies (q = l.glove or not better[q, l.glove]))))
}

// C-LINEUP-04
assert C_LINEUP_04 { all l: Lineup | l.saved = l.fielded and #l.fielded <= 11 }

// C-LINEUP-05
assert C_LINEUP_05 { all l: Lineup | #l.fielded = 0 or #l.fielded >= 7 }

// C-LINEUP-08
assert C_LINEUP_08 {
  all l: Lineup | l.shapeInCatalogue = True and l.preferredInCatalogue = True
}

check C_LINEUP_01 for 6 Player, 2 Lineup
check C_LINEUP_02 for 14 Player, 2 Lineup
check C_LINEUP_03 for 6 Player, 2 Lineup
check C_LINEUP_04 for 6 Player, 2 Lineup
check C_LINEUP_05 for 6 Player, 2 Lineup
check C_LINEUP_08 for 6 Player, 2 Lineup

run sanity { } for 6 Player, 2 Lineup
