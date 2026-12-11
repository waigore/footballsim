module development_non_idempotent_tick

// Broken variant: the idempotence fact is dropped, so applying the same month
// key twice can move the state again. The determinism fact still holds; only
// C-DEV-01's repeat-month half fails.

sig State {}
sig Month {}

sig Tick {
  from: one State,
  seed: one Int,
  month: one Month,
  to: one State
}

fact determinism {
  all t1, t2: Tick |
    (t1.from = t2.from and t1.seed = t2.seed and t1.month = t2.month)
    implies t1.to = t2.to
}

// C-DEV-01
assert C_DEV_01 {
  all t1, t2: Tick |
    (t1.from = t2.from and t1.seed = t2.seed and t1.month = t2.month)
    implies t1.to = t2.to
  all t1, t2: Tick |
    (t2.from = t1.to and t1.seed = t2.seed and t1.month = t2.month)
    implies t2.to = t1.to
}

check C_DEV_01 for 3 Tick, 3 State, 2 Month, 8 Int
