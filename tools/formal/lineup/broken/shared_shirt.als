module lineup_broken_shared_shirt

// Broken variant: nothing keeps the seats distinct, so two starters may share
// one shirt at kick-off and two actives may share one seat after a shape
// change. The model must produce a counterexample for C-LINEUP-07, or the
// negative proof is weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Player { keeper: one Bool }

sig Side {
  fielded: set Player,
  glove: lone Player,
  shirts: Player -> one Int,
  reseats: set Seat
}

sig Seat {
  side: one Side,
  player: one Player,
  shirt: one Int
}

fact shared {
  some s: Side, p, q: s.fielded | p != q and s.shirts[p] = s.shirts[q]
}

// C-LINEUP-07
assert C_LINEUP_07 {
  all s: Side |
    (all p: s.fielded | s.shirts[p] >= 1 and s.shirts[p] <= #s.fielded) and
    (all p, q: s.fielded | p != q implies s.shirts[p] != s.shirts[q]) and
    (all p: s.fielded | (p.keeper = True or p = s.glove) implies s.shirts[p] = 1)
  all x: Seat | x.player in x.side.fielded
  all s: Side {
    all x: s.reseats | x.shirt >= 1 and x.shirt <= #(s.reseats)
    all x, y: s.reseats | x != y implies (x.shirt != y.shirt and x.player != y.player)
    some x: s.reseats | (x.player.keeper = True or x.player = s.glove) and x.shirt = 1
  }
}

check C_LINEUP_07 for 6 Player, 2 Side, 4 Seat
