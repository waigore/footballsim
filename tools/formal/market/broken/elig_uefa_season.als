module market_broken_elig_uefa_season
abstract sig TieCompetition {}
sig UefaTie extends TieCompetition {}
sig TieSeason {}
sig Player {}
sig Club {}
sig TieAppearance {
  tie_player: one Player, tie_club: one Club,
  tie_competition: one TieCompetition, tie_season: one TieSeason
}
fact bad {
  some p: Player, s: TieSeason |
    #({ a: TieAppearance | a.tie_player = p and a.tie_competition in UefaTie and a.tie_season = s }.tie_club) > 1
}
assert C_ELIG_09 {
  all p: Player, s: TieSeason |
    #({ a: TieAppearance | a.tie_player = p and a.tie_competition in UefaTie and a.tie_season = s }.tie_club) <= 1
}
check C_ELIG_09 for 4 but 2 Player, 3 Club, 1 UefaTie, 2 TieSeason
