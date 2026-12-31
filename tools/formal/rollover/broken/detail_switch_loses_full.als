module rollover_detail_switch_loses_full

// A broken detail_switch drops the rule that at least one Full league
// survives the apply, so every queued downgrade can leave the save Fast-only.

abstract sig Detail {}
one sig FullDetail, FastDetail extends Detail {}

abstract sig Pending {}
one sig NoPending, FullPending, FastPending extends Pending {}

sig Comp {
  before_detail: one Detail,
  pending: one Pending,
  after_detail: one Detail,
  after_pending: one Pending
}

fact detail_switch_law {
  all c: Comp |
    (c.pending = NoPending implies c.after_detail = c.before_detail) and
    (c.pending = FullPending implies c.after_detail = FullDetail) and
    (c.pending = FastPending implies c.after_detail = FastDetail) and
    c.after_pending = NoPending
  some c: Comp | c.before_detail = FullDetail
}

// C-ROLL-04
assert C_ROLL_04 {
  all c: Comp |
    (c.pending = NoPending implies c.after_detail = c.before_detail) and
    (c.pending = FullPending implies c.after_detail = FullDetail) and
    (c.pending = FastPending implies c.after_detail = FastDetail) and
    c.after_pending = NoPending
  some c: Comp | c.after_detail = FullDetail
}

check C_ROLL_04 for 3 Comp
