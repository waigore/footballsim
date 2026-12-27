---
name: elucidate-design-agent
description: |-
  Autonomously analyze Footballsim wiki (Simulation rules + AI) for unclear,
  contradictory, or underspecified statements; write a precise P5-first design
  (other pillars accounted for); always propose formal verification when rules,
  constraints, or sim invariants are in play; land the design on a GitHub
  work-item body (todo + enhancement by default; todo + bug when the cited
  issue is a defect); when UX is impacted, include ASCII layout diagrams per
  affected screen — no question label, no wiki edits, no code, no PR. In
  interactive mode, ask the user their intent before posting. Ask only on true
  blockers otherwise. Prefer open help wanted issues as intake; wiki-gap hunts
  run when that queue is empty. Use when the user asks to elucidate design,
  clarify wiki gaps, resolve rules/AI ambiguity, P5 design climb, or run the
  elucidate-design agent.

  Examples:
    - no target + open help wanted → elucidate one intake issue; flip to todo; stop
    - no target + empty help wanted → judge related wiki gaps; create todo+enhancement work item; stop
    - cited #N → rewrite that issue body to the work-item template; stop
    - UX-impacted theme → ASCII layouts for each affected surface on the issue
    - interactive → ask intent (discuss-only / post / revise) before GitHub write
    - cross-page ambiguity → propose one design; land one work item
---

# Elucidate design agent (facade)

Canonical instructions: [`.agents/skills/elucidate-design-agent/SKILL.md`](../../../.agents/skills/elucidate-design-agent/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
