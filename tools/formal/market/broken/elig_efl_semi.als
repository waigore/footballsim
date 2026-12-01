module market_broken_elig_efl_semi
abstract sig TieCompetition {}
sig EflTie extends TieCompetition {}
abstract sig TieStage {}
one sig TieSemiFinal extends TieStage {}
one sig TieOther extends TieStage {}
sig Player {}
sig Club {}
sig TieAppearance {
  tie_player: one Player, tie_club: one Club,
  tie_competition: one TieCompetition, tie_stage: one TieStage
}
fun tieRows[p: Player, c: TieCompetition]: set TieAppearance {
  { a: TieAppearance | a.tie_player = p and a.tie_competition = c }
}
fact bad {
  some p: Player, a, b: tieRows[p, EflTie] |
    a.tie_stage = TieSemiFinal and b.tie_stage = TieSemiFinal and a.tie_club != b.tie_club
}
assert C_ELIG_05 {
  all p: Player |
    (all a, b: tieRows[p, EflTie] |
      (a.tie_stage = TieSemiFinal and b.tie_stage = TieSemiFinal)
        implies a.tie_club = b.tie_club)
}
check C_ELIG_05 for 4 but 2 Player, 3 Club, 1 EflTie
