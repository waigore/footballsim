module season_geometry_broken_two_champions

// Broken variant: the one-Champion fact is removed, so a Finals Series may crown
// two clubs. The model must produce a counterexample for C-GEOM-18.

sig Club {}

sig Tie { home: one Club, away: one Club, winner: lone Club }

sig Finals { ties: set Tie, champions: set Club }

fact someCrowned { some f: Finals | #f.champions > 1 and f.champions in f.ties.winner }

fact played { all t: Tie | t.winner in t.home + t.away }

// C-GEOM-18
assert C_GEOM_18 {
  all f: Finals |
    #f.champions <= 1 and f.champions in f.ties.winner
      and (all t: f.ties | t.winner in t.home + t.away)
}

check C_GEOM_18 for 4 Club, 2 Tie, 1 Finals
