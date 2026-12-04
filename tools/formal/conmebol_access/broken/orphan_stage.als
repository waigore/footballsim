module conmebol_access

// C-CONM-03 broken: a stage belongs to no competition.
sig Association { places: set Place, reserve: set Club }
sig Competition {}
sig Stage { compet: set Competition, size: one Int }
sig Place { compet: one Competition, holder: set Association }
sig Club { association: one Association }
sig Honour { code: one Competition, champion: lone Club }
sig Recopa { lib: one Club, sud: one Club }
fact populated { some Association }
fact conm01 { all p: Place | some p.holder }
fact conm05 { all r: Recopa | r.lib != r.sud }
fact conm06 { all a: Association | #a.places <= #a.reserve }
assert C_CONM_03 { all s: Stage | one s.compet }
check C_CONM_03 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa
