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
  kicked_off: one Bool,
  shirts: Player -> one Int,
  reseats: set Seat,
  shapeInCatalogue: one Bool,
  preferredInCatalogue: one Bool
}

// One seat a mid-match shape change hands to one active player of one side.
sig Seat {
  side: one Lineup,
  player: one Player,
  shirt: one Int
}

sig Pick {
  filled: one Int,
  seats: one Int,
  bar: one Int,
  gap: one Int,
  chosePreferred: one Bool,
  briefed: one Bool,
  hud: one Bool,
  fielded: one Bool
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
  all l: Lineup, p: l.fielded | p.available = True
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

fact lineup03c {
  all l: Lineup, p: l.fielded |
    (p.keeper = True or p = l.glove) implies l.shirts[p] = 1
}

// C-LINEUP-04
fact lineup04 {
  all l: Lineup | l.saved = l.fielded and #l.fielded <= 11
}

// C-LINEUP-05
fact lineup05 {
  all l: Lineup | l.kicked_off = False or #l.fielded = 0 or #l.fielded >= 7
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
  all l: Lineup, p: l.fielded | p.available = True
}

// C-LINEUP-03
assert C_LINEUP_03 {
  all l: Lineup |
    ((some p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (#{ p: l.fielded | p.keeper = True } = 1)) and
    ((no p: Player | p.keeper = True and p.eligible = True and p.available = True) implies
      (one l.glove and l.glove in l.fielded and l.glove.keeper = False and
        (all q: l.fielded | q.keeper = False implies (q = l.glove or not better[q, l.glove]))))
  all l: Lineup, p: l.fielded |
    (p.keeper = True or p = l.glove) implies l.shirts[p] = 1
}

// C-LINEUP-04
assert C_LINEUP_04 { all l: Lineup | l.saved = l.fielded and #l.fielded <= 11 }

// C-LINEUP-05
assert C_LINEUP_05 {
  all l: Lineup | l.kicked_off = False or #l.fielded = 0 or #l.fielded >= 7
}

// C-LINEUP-08
assert C_LINEUP_08 {
  all l: Lineup | l.shapeInCatalogue = True and l.preferredInCatalogue = True
}

check C_LINEUP_01 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_02 for 14 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_03 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_04 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_05 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_08 for 6 Player, 2 Lineup, 2 Pick, 4 Seat

run sanity { } for 6 Player, 2 Lineup, 2 Pick, 4 Seat

// The shirt and selection facts, modelled without a second signature: the
// count of filled shirts, the bar and the gap are Ints, and the shape bits are
// Booleans. A pick is pure when two picks with the same inputs name one shape.

// C-LINEUP-06
fact lineup06 {
  all k: Pick | k.filled >= 0 and k.filled <= 11
  all l: Lineup |
    all p: l.fielded | l.shirts[p] >= 1 and l.shirts[p] <= #l.fielded
  all l: Lineup |
    all p, q: l.fielded | p != q implies l.shirts[p] != l.shirts[q]
}

// C-LINEUP-07
fact lineup07 {
  all k: Pick | k.filled = k.seats
  // Distinct seats per fielded player with every seat inside 1..N: by the
  // pigeonhole that is the contiguous 1..N fill (no explicit range operator).
  all l: Lineup |
    (all p: l.fielded | l.shirts[p] >= 1 and l.shirts[p] <= #l.fielded) and
    (all p, q: l.fielded | p != q implies l.shirts[p] != l.shirts[q]) and
    (all p: l.fielded | (p.keeper = True or p = l.glove) implies l.shirts[p] = 1)
}

// C-LINEUP-07, the seats a mid-match shape change hands out: the actives are
// reseated injectively into contiguous 1..N with the keeper (or stand-in) in
// slot 1 and no two actives sharing a seat.
fact lineup07b {
  all s: Seat | s.player in s.side.fielded
  all l: Lineup {
    all s: l.reseats | s.shirt >= 1 and s.shirt <= #(l.reseats)
    all s, t: l.reseats | s != t implies (s.shirt != t.shirt and s.player != t.player)
    some s: l.reseats | (s.player.keeper = True or s.player = l.glove) and s.shirt = 1
  }
}

// C-LINEUP-09
fact lineup09 {
  all k: Pick | k.chosePreferred = True implies k.gap <= k.bar
}

// C-LINEUP-11
fact lineup11 {
  all k: Pick | k.briefed = k.fielded and k.hud = k.fielded
}

// C-LINEUP-06
assert C_LINEUP_06 {
  all k: Pick | k.filled >= 0 and k.filled <= 11
  all l: Lineup |
    all p: l.fielded | l.shirts[p] >= 1 and l.shirts[p] <= #l.fielded
  all l: Lineup |
    all p, q: l.fielded | p != q implies l.shirts[p] != l.shirts[q]
}

// C-LINEUP-07
assert C_LINEUP_07 {
  all k: Pick | k.filled = k.seats
  all l: Lineup |
    (all p: l.fielded | l.shirts[p] >= 1 and l.shirts[p] <= #l.fielded) and
    (all p, q: l.fielded | p != q implies l.shirts[p] != l.shirts[q]) and
    (all p: l.fielded | (p.keeper = True or p = l.glove) implies l.shirts[p] = 1)
  all s: Seat | s.player in s.side.fielded
  all l: Lineup {
    all s: l.reseats | s.shirt >= 1 and s.shirt <= #(l.reseats)
    all s, t: l.reseats | s != t implies (s.shirt != t.shirt and s.player != t.player)
    some s: l.reseats | (s.player.keeper = True or s.player = l.glove) and s.shirt = 1
  }
}

// C-LINEUP-09
assert C_LINEUP_09 { all k: Pick | k.chosePreferred = True implies k.gap <= k.bar }

// C-LINEUP-10
assert C_LINEUP_10 {
  all k, k2: Pick |
    (k.filled = k2.filled and k.bar = k2.bar and k.gap = k2.gap
      and k.seats = k2.seats)
      implies (k.chosePreferred = k2.chosePreferred)
}

// C-LINEUP-11
assert C_LINEUP_11 {
  all k: Pick | k.briefed = k.fielded and k.hud = k.fielded
}

check C_LINEUP_06 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_07 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_09 for 6 Player, 2 Lineup, 2 Pick, 4 Seat
check C_LINEUP_10 for 6 Player, 2 Lineup, 4 Pick, 4 Seat
check C_LINEUP_11 for 6 Player, 2 Lineup, 2 Pick, 4 Seat

run picks { some k: Pick | k.filled = 11 and k.seats = 11 } for 6 Player, 2 Lineup, 2 Pick, 4 Seat
