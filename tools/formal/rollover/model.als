module rollover

open util/ordering[Step] as ord

// The season bump moves index and label together by one. A run's trace maps
// every declared step to a position so that each step is visited exactly once
// and in the declared order.

sig Step {}

sig Seed {
  index: one Int,
  label: one Int
}

sig Bump {
  from: one Seed,
  to: one Seed
}

sig Run {
  trace: Step -> one Int
}

fact bump {
  all b: Bump |
    b.to.index = plus[b.from.index, 1] and
    b.to.label = plus[b.from.label, 1]
}

fact trace_complete {
  all r: Run, s: Step | r.trace[s] >= 1 and r.trace[s] <= #Step
}

fact trace_unique {
  all r: Run, s, t: Step | s != t implies r.trace[s] != r.trace[t]
}

fact trace_ordered {
  all r: Run, s, t: Step | ord/lt[s, t] implies r.trace[s] < r.trace[t]
}

// C-ROLL-01
assert C_ROLL_01 {
  all b: Bump |
    b.to.index = plus[b.from.index, 1] and b.to.label = plus[b.from.label, 1]
}

// C-ROLL-02
assert C_ROLL_02 {
  all r: Run, s: Step | r.trace[s] >= 1 and r.trace[s] <= #Step
  all r: Run, s, t: Step | s != t implies r.trace[s] != r.trace[t]
  all r: Run, s, t: Step | ord/lt[s, t] implies r.trace[s] < r.trace[t]
}

check C_ROLL_01 for 2 Seed, 1 Bump, 0 Step, 0 Run
check C_ROLL_02 for 0 Seed, 0 Bump, 4 Step, 1 Run
run sanity { } for 2 Seed, 1 Bump, 4 Step, 1 Run
