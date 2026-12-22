module conmebol_access

// C-CONM-09 broken: two payouts share club, competition, and tag.
sig Association { places: set Place, reserve: set Club }
sig Competition {}
sig Stage { compet: one Competition, size: one Int }
sig Place { compet: one Competition, holder: one Association }
sig Club { association: one Association }
sig Honour { code: one Competition, champion: lone Club }
sig Recopa { lib: one Club, sud: one Club }
sig PrizePayout { club: one Club, compet: one Competition, tag: one Int, amount: one Int }
fact populated { some Association }
fact conm05 { all r: Recopa | r.lib != r.sud }
fact conm06 { all a: Association | #a.places <= #a.reserve }
fact positive { all p: PrizePayout | p.amount > 0 }
assert C_CONM_09 {
  all disj p1, p2: PrizePayout |
    not (p1.club = p2.club and p1.compet = p2.compet and p1.tag = p2.tag)
}
check C_CONM_09 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa, 4 PrizePayout
