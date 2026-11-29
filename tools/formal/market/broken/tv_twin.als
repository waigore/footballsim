module market_broken_tv_twin

// Broken variant: the no-twin fact is removed, so a competition may post a
// commercial TV row beside its prize line. The model must produce a
// counterexample for C-PRIZE-02, or the negative proof is weaker than the code.

enum PrizeShape { LeaguePlace, CupRound, CupChampion, UefaPlace, UefaWin, UefaRound }

sig Club {}

sig PrizeBook {
  shape: one PrizeShape,
  named: set Club,
  lines: named -> set Int,
  twins: set Club
}

fact someTwin { some b: PrizeBook | some b.twins }

// C-PRIZE-02
assert C_PRIZE_02 { all b: PrizeBook | no b.twins }

check C_PRIZE_02 for 3 Club, 3 PrizeBook, 3 Int
