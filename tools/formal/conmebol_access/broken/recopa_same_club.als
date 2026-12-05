module conmebol_access

// C-CONM-05 broken: a Recopa pairs a club with itself.
sig Association { places: set Place, reserve: set Club }
sig Competition {}
sig Stage { compet: one Competition, size: one Int }
sig Place { compet: one Competition, holder: set Association }
sig Club { association: one Association }
sig Honour { code: one Competition, champion: lone Club }
sig Recopa { lib: one Club, sud: one Club }
fact populated { some Association }
fact conm01 { all p: Place | some p.holder }
fact conm06 { all a: Association | #a.places <= #a.reserve }
assert C_CONM_05 { all r: Recopa | r.lib != r.sud }
check C_CONM_05 for 4 Association, 2 Competition, 4 Stage, 8 Place, 6 Club, 2 Honour, 2 Recopa
