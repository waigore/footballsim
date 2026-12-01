module rollover_step_skipped

open util/ordering[Step] as ord

sig Step {}

sig Run {
  trace: Step -> one Int
}

fact trace_unique {
  all r: Run, s, t: Step | s != t implies r.trace[s] != r.trace[t]
}

fact trace_ordered {
  all r: Run, s, t: Step | ord/lt[s, t] implies r.trace[s] < r.trace[t]
}

// C-ROLL-02
assert C_ROLL_02 {
  all r: Run, s: Step | r.trace[s] >= 1 and r.trace[s] <= #Step
  all r: Run, s, t: Step | s != t implies r.trace[s] != r.trace[t]
  all r: Run, s, t: Step | ord/lt[s, t] implies r.trace[s] < r.trace[t]
}

check C_ROLL_02 for 4 Step, 1 Run
