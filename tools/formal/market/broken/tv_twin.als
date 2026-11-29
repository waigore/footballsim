module market_broken_tv_twin

// Broken variant: the one-line-per-crown fact is removed, so a competition may
// book a second row for the same club and crown (the commercial TV twin). The
// model must produce a counterexample for C-PRIZE-02, or the negative proof is
// weaker than the code.

sig Club {}
sig Crown {}

sig PrizeLine {
  prize_club: one Club,
  prize_crown: one Crown,
  prize_amount: one Int
}

fact someTwins {
  some disj p, q: PrizeLine | p.prize_club = q.prize_club and p.prize_crown = q.prize_crown
}

// C-PRIZE-02
assert C_PRIZE_02 {
  all p, q: PrizeLine |
    p.prize_club = q.prize_club and p.prize_crown = q.prize_crown implies p = q
}

check C_PRIZE_02 for 4
