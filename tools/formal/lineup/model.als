module lineup

// The XI composition facts: eligibility, availability, the keeper slot and the
// saved XI. A Player carries three bits the lineup reads: whether he is
// eligible for the competition, whether he is available (fit), and whether he
// is a keeper. A Lineup holds the XI the save keeps and the XI the paths field.

sig Player {
  eligible: one Bool,
  available: one Bool,
  keeper: one Bool
}

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Lineup {
  saved: set Player,
  fielded: set Player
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

// C-LINEUP-04
fact lineup04 {
  all l: Lineup | l.saved = l.fielded and #l.fielded <= 11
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
    (some p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (#{ p: l.fielded | p.keeper = True } = 1)
}

// C-LINEUP-04
assert C_LINEUP_04 { all l: Lineup | l.saved = l.fielded and #l.fielded <= 11 }

check C_LINEUP_01 for 6 Player, 2 Lineup
check C_LINEUP_02 for 14 Player, 2 Lineup
check C_LINEUP_03 for 6 Player, 2 Lineup
check C_LINEUP_04 for 6 Player, 2 Lineup

run sanity { } for 6 Player, 2 Lineup
