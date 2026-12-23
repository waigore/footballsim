module season_geometry_broken_j2_level_lower_seed

// Broken variant: a level J2 play-off tie no longer keeps the higher seed
// through, so the lower seed may advance after 90 minutes. The model must
// produce a counterexample for C-GEOM-19.

sig Club {}

sig J2Tie { high: one Club, low: one Club, highGoals: one Int, lowGoals: one Int, through: one Club }

sig JSwap { down: set Club, up: set Club, playoffWinner: one Club, closedFloor: set Club }

fact bad {
  (all t: J2Tie | t.high != t.low and t.through in t.high + t.low
    and (t.highGoals > t.lowGoals implies t.through = t.high)
    and (t.highGoals < t.lowGoals implies t.through = t.low))
  and (all s: JSwap | #s.down = 3 and #s.up = 2 and s.playoffWinner not in s.up
    and no s.closedFloor & (s.up + s.playoffWinner))
}

// C-GEOM-19
assert C_GEOM_19 {
  (all t: J2Tie | t.highGoals = t.lowGoals implies t.through = t.high)
  and (all s: JSwap | #(s.up + s.playoffWinner) = #s.down
    and no s.closedFloor & (s.up + s.playoffWinner))
}

check C_GEOM_19 for 6 Club, 2 J2Tie, 1 JSwap, 5 Int
