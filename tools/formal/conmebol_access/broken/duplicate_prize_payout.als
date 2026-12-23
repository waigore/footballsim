module conmebol_access

// C-CONM-09 broken: settlement drops the once-only guard, so two payouts may
// share a club, competition, and tag.
sig Association { places: set Place, reserve: set Club }
sig Competition {}
sig Place { compet: one Competition, holder: one Association }
sig Club { association: one Association }
sig PrizePayout { club: one Club, compet: one Competition, tag: one Int, amount: one Int }
fact populated { some Association }
fact conm09_loose { all p: PrizePayout | p.amount > 0 }
assert C_CONM_09 {
  all disj p1, p2: PrizePayout |
    not (p1.club = p2.club and p1.compet = p2.compet and p1.tag = p2.tag)
}
check C_CONM_09 for 4 Association, 2 Competition, 8 Place, 6 Club, 4 PrizePayout
