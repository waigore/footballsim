module conmebol_access

// C-CONM-01 broken: the title holder is seated inside its association's base
// places, so a domestic entrant loses its berth.
sig Association { places: set Place, reserve: set Club, base: one Int }
sig Competition {}
sig Place { compet: one Competition, holder: one Association }
sig Club { association: one Association }
abstract sig Kind {}
one sig Domestic, Bonus extends Kind {}
sig Berth { owner: one Association, entrant: one Club, kind: one Kind }
sig Title { winner: one Club }
fact populated { some Association }
fact conm01_displaced {
  all a: Association | a.base >= 0 and a.base <= 3
  all b: Berth | b.entrant.association = b.owner
  all disj b1, b2: Berth | b1.entrant != b2.entrant
  all t: Title | some b: Berth | b.entrant = t.winner and b.kind = Bonus
  all b: Berth | b.kind = Bonus implies some t: Title | t.winner = b.entrant
  all a: Association | #{b: Berth | b.owner = a} = a.base
}
assert C_CONM_01_holder {
  all a: Association | #{b: Berth | b.owner = a and b.kind = Domestic} >= a.base
}
check C_CONM_01_holder for 4 Association, 2 Competition, 8 Place, 6 Club, 6 Berth, 2 Title, 5 Int
