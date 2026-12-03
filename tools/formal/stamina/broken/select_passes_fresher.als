module stamina_select_passes_fresher

open util/ordering[Condition]

abstract sig Bool {}
one sig Yes extends Bool {}
one sig No extends Bool {}

sig Condition {}

sig Candidate {
  condition: one Condition,
  overall: one Condition
}

sig Choice {
  picked: one Candidate,
  passed: lone Candidate,
  short: one Bool
}

// Broken: nothing stops the fresher equal-overall body being passed over.
fact may_pass_fresher {
  some ch: Choice | some ch.passed and
    gt[ch.passed.condition, ch.picked.condition] and
    gte[ch.passed.overall, ch.picked.overall]
}

// C-STAM-07
assert C_STAM_07 {
  all ch: Choice | some ch.passed implies
    not (gt[ch.passed.condition, ch.picked.condition] and
         gte[ch.passed.overall, ch.picked.overall])
}

check C_STAM_07 for 3 Choice, 4 Candidate, 8 Condition
