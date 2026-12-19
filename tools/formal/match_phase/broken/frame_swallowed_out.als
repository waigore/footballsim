module match_phase_frame_swallowed_out

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

abstract sig ShotBranch {}
one sig Planned, Save, Frame, Miss, Loose extends ShotBranch {}

abstract sig Verdict {}
one sig GoalMouth, Post, Bar, Out extends Verdict {}

sig GoalLineCross {
  branch: one ShotBranch,
  verdict: one Verdict
}

// C-PHASE-39
// A frame-aimed shot that crosses the post or bar band may be swallowed as out.
assert C_PHASE_39 {
  all c: GoalLineCross | not (c.branch = Frame and c.verdict = Out)
}

check C_PHASE_39 for 1 GoalLineCross
