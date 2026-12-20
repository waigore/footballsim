module substitutions

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Cover {}
one sig NoCover extends Cover {}
one sig StandIn extends Cover {}
one sig BenchKeeper extends Cover {}

abstract sig Role {}
one sig Goalkeeper, CentreBack, HoldingMid, RightBack, LeftBack, Striker extends Role {}

abstract sig Cause {}
one sig NoCause, Fatigue, Foul extends Cause {}

sig Team {
  bench_named: one Int,
  named_cap: one Int,
  bench_out: one Int,
  players_on: one Int,
  entry_out: one Bool,
  changes_made: one Int,
  change_limit: one Int,
  windows_used: one Int,
  window_limit: one Int,
  final_window_changes: one Int,
  final_window_windows: one Int,
  final_window_refused: one Bool,
  stale_stoppage_tokens: one Int,
  reused_prior_windows: one Int,
  ordinary_batch_changes: one Int,
  follow_on_below_floor: one Bool,
  ordinary_reserve_spent: one Bool,
  extra_time: one Bool,
  et_granted: one Int,
  et_allowed: one Bool,
  keeper_on: one Bool,
  cover_kind: one Cover,
  cover_changes: one Int,
  cover_windows: one Int
}

sig Candidate {
  role: one Role,
  score: one Int,
  number: one Int,
  appeared: one Bool
}

sig Bench {
  want: one Role,
  same_group_available: one Bool,
  chosen: one Candidate,
  offered: set Candidate
}

sig Injury {
  replaced: one Bool,
  changes: one Int,
  windows: one Int,
  open_play: one Bool,
  token_advanced: one Bool,
  keeper: one Bool,
  cover: one Cover,
  same_group_empty: one Bool,
  unused_outfield: one Bool,
  replace_available: one Bool,
  played_short: one Bool
}

sig Side {
  cause: one Cause,
  open_play: one Bool,
  picked_keeper: one Bool,
  foul_victim: one Bool
}

sig Entry {
  fresh_wrong: one Bool
}

sig TiredLegs {
  fired: one Bool,
  off_ok: one Bool,
  below_floor: one Bool,
  too_early: one Bool,
  gap_short: one Bool,
  roll_over_cap: one Bool,
  follow_roll_over_cap: one Bool
}

fact someWorld { some t: Team | t.keeper_on = True }
fact someBench { some b: Bench | some b.offered }
fact someInjury { some i: Injury | i.replaced = True }
fact someSide { some s: Side | s.cause = Fatigue }
fact someEntry { some e: Entry | e.fresh_wrong = False }
fact someTired { some t: TiredLegs | t.fired = True }

fact sub01 {
  all t: Team | t.bench_named <= t.named_cap
}

fact sub02 {
  all t: Team | t.changes_made <= t.change_limit
}

fact sub03 {
  all t: Team | t.windows_used <= t.window_limit
}

fact sub03share {
  all t: Team |
    t.final_window_changes >= 0 and t.final_window_changes <= 3 and
    t.final_window_windows <= 1 and
    (t.final_window_changes >= 2 implies
      (t.final_window_windows = 1 and t.final_window_refused = False))
}

fact sub03token {
  all t: Team |
    t.stale_stoppage_tokens = 0 and t.reused_prior_windows = 0
}

fact sub14batch {
  all t: Team |
    t.ordinary_batch_changes >= 0 and t.ordinary_batch_changes <= 3 and
    t.follow_on_below_floor = False and t.ordinary_reserve_spent = False
}

fact sub06 {
  all t: Team | t.keeper_on = True
}

fact sub07 {
  all t: Team |
    (t.cover_kind = StandIn implies (t.cover_changes = 0 and t.cover_windows = 0)) and
    (t.cover_kind = BenchKeeper implies (t.cover_changes = 1 and t.cover_windows = 0))
}

fact sub05 {
  all t: Team |
    t.et_granted >= 0 and t.et_granted <= 1 and
    (t.et_granted = 1 implies (t.extra_time = True and t.et_allowed = True))
}

fact sub04injury {
  all i: Injury |
    (i.replaced = True implies (i.changes = 1 and i.windows <= 1)) and
    (i.replaced = False implies (i.changes = 0 and i.windows = 0)) and
    ((i.open_play = True and i.replaced = True) implies i.token_advanced = True) and
    (i.keeper = True implies
      (i.replaced = True implies (i.cover = BenchKeeper and i.windows = 0))) and
    ((i.same_group_empty = True and i.unused_outfield = True and i.replace_available = True)
      implies i.played_short = False)
}

fact sub08pick {
  all b: Bench |
    b.chosen in b.offered and
    b.chosen.appeared = False and
    (b.same_group_available = True implies b.chosen.role = b.want) and
    (all c: b.offered - b.chosen |
      (c.appeared = False and (b.same_group_available = False or c.role = b.want))
        implies (c.score < b.chosen.score or
          (c.score = b.chosen.score and c.number > b.chosen.number)))
}

fact sub09cause {
  all s: Side |
    (s.cause = Fatigue implies (s.open_play = True and s.picked_keeper = False)) and
    (s.cause = Foul implies s.foul_victim = True)
}

fact sub10entry {
  all e: Entry | e.fresh_wrong = False
}

fact sub11whoOff {
  all t: TiredLegs |
    t.fired = True implies (t.off_ok = True and t.below_floor = False)
}

fact sub12trigger {
  all t: TiredLegs |
    t.fired = True implies (t.too_early = False and t.gap_short = False and
      t.roll_over_cap = False and t.follow_roll_over_cap = False)
}

fact sub13bench {
  all t: Team |
    t.bench_out = 0 and t.entry_out = False and
    ((t.players_on >= 7 and t.players_on < 11) implies t.bench_named = 0)
}

// C-SUB-01
assert C_SUB_01 {
  all t: Team | t.bench_named <= t.named_cap
}

// C-SUB-02
assert C_SUB_02 {
  all t: Team | t.changes_made <= t.change_limit
}

// C-SUB-03
assert C_SUB_03 {
  all t: Team |
    t.windows_used <= t.window_limit and
    t.final_window_changes >= 0 and t.final_window_changes <= 3 and
    t.final_window_windows <= 1 and
    (t.final_window_changes >= 2 implies
      (t.final_window_windows = 1 and t.final_window_refused = False)) and
    t.stale_stoppage_tokens = 0 and t.reused_prior_windows = 0
}

// C-SUB-04
assert C_SUB_04 {
  all t: Team | t.changes_made <= t.change_limit and t.windows_used <= t.window_limit
  all i: Injury |
    (i.replaced = True implies (i.changes = 1 and i.windows <= 1)) and
    (i.replaced = False implies (i.changes = 0 and i.windows = 0)) and
    ((i.open_play = True and i.replaced = True) implies i.token_advanced = True) and
    (i.keeper = True implies
      (i.replaced = True implies (i.cover = BenchKeeper and i.windows = 0))) and
    ((i.same_group_empty = True and i.unused_outfield = True and i.replace_available = True)
      implies i.played_short = False)
}

// C-SUB-05
assert C_SUB_05 {
  all t: Team |
    t.et_granted = 1 implies (t.extra_time = True and t.et_allowed = True)
}

// C-SUB-06
assert C_SUB_06 {
  all t: Team | t.keeper_on = True
}

// C-SUB-07
assert C_SUB_07 {
  all t: Team |
    (t.cover_kind = StandIn implies (t.cover_changes = 0 and t.cover_windows = 0)) and
    (t.cover_kind = BenchKeeper implies (t.cover_changes = 1 and t.cover_windows = 0))
}

// C-SUB-08
assert C_SUB_08 {
  all b: Bench |
    b.chosen in b.offered and
    b.chosen.appeared = False and
    (b.same_group_available = True implies b.chosen.role = b.want) and
    (all c: b.offered - b.chosen |
      (c.appeared = False and (b.same_group_available = False or c.role = b.want))
        implies (c.score < b.chosen.score or
          (c.score = b.chosen.score and c.number > b.chosen.number)))
}

// C-SUB-09
assert C_SUB_09 {
  all s: Side |
    (s.cause = Fatigue implies (s.open_play = True and s.picked_keeper = False)) and
    (s.cause = Foul implies s.foul_victim = True)
}

// C-SUB-10
assert C_SUB_10 {
  all e: Entry | e.fresh_wrong = False
}

// C-SUB-11
assert C_SUB_11 {
  all t: TiredLegs |
    t.fired = True implies (t.off_ok = True and t.below_floor = False)
}

// C-SUB-12
assert C_SUB_12 {
  all t: TiredLegs |
    t.fired = True implies (t.too_early = False and t.gap_short = False and
      t.roll_over_cap = False and t.follow_roll_over_cap = False)
}

// C-SUB-13
assert C_SUB_13 {
  all t: Team |
    t.bench_out = 0 and t.entry_out = False and
    ((t.players_on >= 7 and t.players_on < 11) implies t.bench_named = 0)
}

// C-SUB-14
assert C_SUB_14 {
  all t: Team |
    t.ordinary_batch_changes >= 0 and t.ordinary_batch_changes <= 3 and
    t.follow_on_below_floor = False and t.ordinary_reserve_spent = False
}

check C_SUB_01 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_02 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_03 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_04 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_05 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_06 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_07 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_08 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_09 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_10 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_11 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_12 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_13 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
check C_SUB_14 for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
run sanity { } for 3 Team, 3 Bench, 3 Candidate, 2 Injury, 3 Side, 2 Entry, 2 TiredLegs
