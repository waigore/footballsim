module rollover_step_repeated

// Broken variant: the trace is not injective, so one step can repeat another
// step's position. The model must produce a counterexample for C-ROLL-02.

open util/ordering[Step] as ord

sig Step {}

sig Run {
  trace: Step -> one Int
}

fact trace_complete {
  all r: Run, s: Step | r.trace[s] >= 1 and r.trace[s] <= #Step
}

fact repeats {
  some r: Run, disj s, t: Step | r.trace[s] = r.trace[t]
}

// C-ROLL-02
assert C_ROLL_02 {
  all r: Run, s: Step | r.trace[s] >= 1 and r.trace[s] <= #Step
  all r: Run, s, t: Step | s != t implies r.trace[s] != r.trace[t]
  all r: Run, s, t: Step | ord/lt[s, t] implies r.trace[s] < r.trace[t]
}

check C_ROLL_02 for 4 Step, 1 Run
