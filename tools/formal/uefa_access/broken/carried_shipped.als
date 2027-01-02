module uefa_access

// C-UEFA-14 broken: a shipped association falls back to a carried entry.

sig Rank {}
sig Association { rank: one Rank, places: set Place, reserve: set Club }
sig Eps in Association {}
sig Carried in Association {}
sig Competition {}
sig Place { competition: one Competition }
sig Club { association: one Association, seeded: lone Competition }
sig Pot { order: one Int }
sig Honour { code: one Competition, holder: lone Club }

fact populated { some Association }
fact uefa01 { all p: Place | some a: Association | p in a.places }
fact uefa02 { #Eps <= 2 }
fact uefa03 { all h: Honour | lone h.holder }
fact uefa04 { all c: Club | one c.association }
fact uefa05 { all c: Club | lone c.seeded }
fact uefa06 { all a: Association | one a.rank }
fact uefa07 { all p: Place | one p.competition }
fact uefa09 { all a: Association | one a.rank }
fact C_UEFA_14_broken { some Carried }

assert C_UEFA_14 { no Carried }

check C_UEFA_14 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
