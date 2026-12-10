module substitutions_broken_fatigue_closed_play

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Cause {}
one sig NoCause, Fatigue, Foul extends Cause {}

sig Side {
  cause: one Cause,
  open_play: one Bool,
  picked_keeper: one Bool
}

fact someFatigue { some s: Side | s.cause = Fatigue and s.open_play = False and s.picked_keeper = True }

// C-SUB-09
assert C_SUB_09 {
  all s: Side | (s.cause = Fatigue) implies (s.open_play = True and s.picked_keeper = False)
}

check C_SUB_09 for 2 Side
