module market_broken_elig_third_club
abstract sig TieCompetition {}
sig DomesticTie extends TieCompetition {}
abstract sig TieStage {}
one sig TieRound extends TieStage {}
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
  some p: Player, c: DomesticTie | #(tieRows[p, c].tie_club) > 2
}
assert C_ELIG_04 {
  all p: Player, c: DomesticTie |
    #(tieRows[p, c].tie_club) <= 2 and
    (all a, b: tieRows[p, c] | a.tie_stage = b.tie_stage implies a.tie_club = b.tie_club)
}
check C_ELIG_04 for 4 but 3 Player, 4 Club, 2 DomesticTie
