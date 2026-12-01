module market_broken_prize_missing_line
enum PrizeShape { LeaguePlace, CupRound, CupChampion, UefaPlace, UefaWin, UefaRound }
sig Club {}
sig PrizeBook {
  shape: one PrizeShape, named: set Club, lines: named -> set Int, twins: set Club
}
fact bad { some b: PrizeBook | some c: b.named | no b.lines[c] }
assert C_PRIZE_01 {
  all b: PrizeBook | all c: b.named | some b.lines[c]
}
check C_PRIZE_01 for 3 Club, 3 PrizeBook, 3 Int
