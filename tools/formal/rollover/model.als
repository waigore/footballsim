module rollover

open util/ordering[Step] as ord

// The season bump moves index and label together by one. A run's trace maps
// every declared step to a position so that each step is visited exactly once
// and in the declared order. A Comp models one queued detail_switch: the
// pending value replaces the stored detail, pending clears, and at least one
// Full league survives the apply.

sig Step {}

sig Seed {
  index: one Int,
  label: one Int
}

sig Bump {
  from: one Seed,
  to: one Seed
}

abstract sig CycleRole {}
one sig Finishing, Other extends CycleRole {}

sig Cycle {
  role: one CycleRole,
  from_seed: one Seed,
  to_seed: one Seed,
  clock_from: one Int,
  clock_to: one Int
}

sig Run {
  trace: Step -> one Int
}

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

abstract sig ClubKind {}
one sig StubClub, FastClub extends ClubKind {}

abstract sig Flag {}
one sig Yes, No extends Flag {}

sig Club {
  kind: one ClubKind,
  senior: one Int,
  gk: one Int,
  minted: one Int
}

sig Mint {
  at: one Club,
  unique_id: one Flag,
  age: one Int,
  dob_synced: one Flag,
  height: one Int,
  role: one Flag,
  number: one Int,
  number_unique: one Flag,
  sub_range: one Flag,
  card: one Flag,
  contract: one Flag
}

fact bump {
  all b: Bump |
    b.to.index = plus[b.from.index, 1] and
    b.to.label = plus[b.from.label, 1]
}

fact scoped_cycle_bump {
  all c: Cycle |
    (c.role = Finishing implies (
      c.to_seed.index = plus[c.from_seed.index, 1] and
      c.to_seed.label = plus[c.from_seed.label, 1]
    )) and
    (c.role = Other implies (
      c.to_seed.index = c.from_seed.index and
      c.to_seed.label = c.from_seed.label
    )) and
    c.clock_from <= c.clock_to
  some c: Cycle | c.role = Finishing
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

fact detail_switch_law {
  all c: Comp |
    (c.pending = NoPending implies c.after_detail = c.before_detail) and
    (c.pending = FullPending implies c.after_detail = FullDetail) and
    (c.pending = FastPending implies c.after_detail = FastDetail) and
    c.after_pending = NoPending
  some c: Comp | c.before_detail = FullDetail
  some c: Comp | c.after_detail = FullDetail
}

fact replenish_law {
  all c: Club |
    c.senior >= 0 and c.gk >= 0 and c.minted >= 0 and
    (c.kind = FastClub implies c.senior >= 18 and c.gk >= 2) and
    (c.kind = StubClub implies c.minted = 0)
  all m: Mint |
    m.at.kind = FastClub and
    m.unique_id = Yes and
    m.age >= 18 and m.age <= 25 and
    m.dob_synced = Yes and
    m.height >= 160 and m.height <= 210 and
    m.role = Yes and
    m.number >= 1 and m.number <= 99 and
    m.number_unique = Yes and
    m.sub_range = Yes and
    m.card = Yes and
    m.contract = Yes
  some c: Club | c.kind = FastClub
  some c: Club | c.kind = StubClub
  some Mint
}

// C-ROLL-01
assert C_ROLL_01 {
  all b: Bump |
    b.to.index = plus[b.from.index, 1] and b.to.label = plus[b.from.label, 1]
  all c: Cycle |
    (c.role = Finishing implies (
      c.to_seed.index = plus[c.from_seed.index, 1] and
      c.to_seed.label = plus[c.from_seed.label, 1]
    )) and
    (c.role = Other implies (
      c.to_seed.index = c.from_seed.index and
      c.to_seed.label = c.from_seed.label
    )) and
    c.clock_from <= c.clock_to
}

// C-ROLL-02
assert C_ROLL_02 {
  all r: Run, s: Step | r.trace[s] >= 1 and r.trace[s] <= #Step
  all r: Run, s, t: Step | s != t implies r.trace[s] != r.trace[t]
  all r: Run, s, t: Step | ord/lt[s, t] implies r.trace[s] < r.trace[t]
}

// C-ROLL-03
assert C_ROLL_03 {
  all c: Club |
    (c.kind = FastClub implies c.senior >= 18 and c.gk >= 2) and
    (c.kind = StubClub implies c.minted = 0)
  all m: Mint |
    m.at.kind = FastClub and
    m.unique_id = Yes and
    m.age >= 18 and m.age <= 25 and
    m.dob_synced = Yes and
    m.height >= 160 and m.height <= 210 and
    m.role = Yes and
    m.number >= 1 and m.number <= 99 and
    m.number_unique = Yes and
    m.sub_range = Yes and
    m.card = Yes and
    m.contract = Yes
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

check C_ROLL_01 for 2 Seed, 1 Bump, 4 Step, 1 Run, 3 Comp, 2 Cycle, 2 Club, 2 Mint, 9 Int
check C_ROLL_02 for 0 Seed, 0 Bump, 4 Step, 1 Run, 3 Comp, 0 Cycle, 2 Club, 2 Mint, 9 Int
check C_ROLL_03 for 0 Seed, 0 Bump, 0 Step, 0 Run, 0 Comp, 0 Cycle, 2 Club, 3 Mint, 9 Int
check C_ROLL_04 for 0 Seed, 0 Bump, 0 Step, 0 Run, 3 Comp, 0 Cycle, 2 Club, 2 Mint, 9 Int
run sanity { } for 2 Seed, 1 Bump, 4 Step, 1 Run, 3 Comp, 2 Cycle, 2 Club, 2 Mint, 9 Int
