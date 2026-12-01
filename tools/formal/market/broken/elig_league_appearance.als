module market_broken_elig_league_appearance

abstract sig TieCompetition {}
sig LeagueTie extends TieCompetition {}
sig SupercupTie extends TieCompetition {}
sig DomesticTie extends TieCompetition {}
sig Player {}
sig Club {}
sig TieAppearance {
  tie_player: one Player,
  tie_club: one Club,
  tie_competition: one TieCompetition
}

fact bad { some a: TieAppearance | a.tie_competition in LeagueTie }

assert C_ELIG_02 { no a: TieAppearance | a.tie_competition in LeagueTie + SupercupTie }

check C_ELIG_02 for 3 but 2 Player, 2 Club, 2 LeagueTie, 1 SupercupTie, 1 DomesticTie, 3 TieAppearance
