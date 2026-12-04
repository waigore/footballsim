module uefa_access

// C-UEFA-04 broken: a seeded club carries no association.

sig Rank {}
sig Association { rank: one Rank, places: set Place, reserve: set Club }
sig Eps in Association {}
sig Competition {}
sig Place { competition: one Competition }
sig Club { association: lone Association, seeded: lone Competition }
sig Pot { order: one Int }
sig Honour { code: one Competition, holder: lone Club }

fact populated { some Association }
fact uefa01 { all p: Place | some a: Association | p in a.places }
fact uefa02 { #Eps <= 2 }
fact uefa03 { all h: Honour | lone h.holder }
fact C_UEFA_04_broken { some c: Club | no c.association }
fact uefa05 { all c: Club | lone c.seeded }
fact uefa06 { all a: Association | one a.rank }
fact uefa07 { all p: Place | one p.competition }
fact uefa09 { all a: Association | one a.rank }

assert C_UEFA_04 { all c: Club | one c.association }

check C_UEFA_04 for 4 Association, 4 Rank, 2 Competition, 8 Place, 4 Club, 4 Pot, 2 Honour
