module conmebol_access

// C-CONM-01 broken: a world save seats a carried-over stub for a shipped
// association instead of an archived league-table or cup-winner entrant.

sig Association { places: set Place, reserve: set Club }
sig Competition {}
sig Place { compet: one Competition, holder: one Association }
sig Club { association: one Association }
abstract sig Kind {}
one sig Domestic, Bonus extends Kind {}
sig Berth { owner: one Association, entrant: one Club, kind: one Kind }
sig Shipped in Association {}
sig CarriedOver in Club {}

fact populated { some Association }
fact conm01_broken { some b: Berth | b.owner in Shipped and b.entrant in CarriedOver }

assert C_CONM_01_world {
  all b: Berth | b.owner in Shipped implies b.entrant not in CarriedOver
}

check C_CONM_01_world for 4 Association, 2 Competition, 8 Place, 6 Club, 6 Berth
