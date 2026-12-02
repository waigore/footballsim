module lineup_broken_off_catalogue_shape

// Broken variant: nothing forces the fielded or the preferred shape onto the
// closed catalogue, so a side may kick off in a shape nobody authored. The
// model must produce a counterexample for C-LINEUP-08, or the negative proof is
// weaker than the code.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Shape { inCatalogue: one Bool }

sig Lineup { shape: one Shape, preferred: one Shape }

fact offCatalogue { some s: Shape | s.inCatalogue = False }

// C-LINEUP-08
assert C_LINEUP_08 {
  all l: Lineup | l.shape.inCatalogue = True and l.preferred.inCatalogue = True
}

check C_LINEUP_08 for 2 Lineup, 4 Shape
