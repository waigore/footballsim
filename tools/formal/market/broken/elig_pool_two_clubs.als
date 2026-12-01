module market_broken_elig_pool_two_clubs
abstract sig TieCompetition {}
sig UefaTie extends TieCompetition {}
abstract sig TieStage {}
one sig TieQualifying extends TieStage {}
one sig TieGroup extends TieStage {}
sig Player {}
sig Club {}
sig TieAppearance {
  tie_player: one Player, tie_club: one Club,
  tie_competition: one TieCompetition, tie_stage: one TieStage
}
fun tiePoolRows[p: Player]: set TieAppearance {
  { a: TieAppearance | a.tie_player = p and a.tie_competition in UefaTie }
}
fact bad {
  some p: Player |
    (some a: tiePoolRows[p] | a.tie_stage not in TieQualifying) and #(tiePoolRows[p].tie_club) > 1
}
assert C_ELIG_06 {
  all p: Player |
    (some a: tiePoolRows[p] | a.tie_stage not in TieQualifying) implies
      #(tiePoolRows[p].tie_club) <= 1
}
check C_ELIG_06 for 4 but 2 Player, 3 Club, 1 UefaTie
