module market_broken_amort_after_disposal
sig Season {}
sig Slice { season: one Season }
sig Deal { disposedIn: lone Season, slices: set Slice }
fact bad { some d: Deal | some d.disposedIn and some s: d.slices | s.season = d.disposedIn }
assert C_AMORT_03 {
  all d: Deal | some d.disposedIn implies no s: d.slices | s.season = d.disposedIn
}
check C_AMORT_03 for 3 Deal, 3 Season, 4 Slice
