---
name: file-github-issue
description: |-
  File a GitHub issue from a user bug/defect report or feature request:
  classify type, interview for missing details (platform only if stated or
  clearly relevant; else all platforms; map seed when layout/generation
  repro would benefit), search open duplicates and confirm with the user if
  any match, analyze (incl. wiki Simulation rules alignment), ensure labels
  help wanted + bug|enhancement, submit via gh without a final draft confirm. Confirm with
  the user before noting a wiki follow-up when rules conflict or are silent.
  Always consider formal verification; offer it when rules, constraints, or
  sim invariants are in play (confirm before adding); N/A for pure UI/UX.
  Use when the user reports a bug, defect, issue, broken behavior, or asks
  for a feature / enhancement, or when they ask to file/log a GitHub issue.
  For large, multi-system, or ambiguous features, hand off to
  capture-requirements instead.

  Examples:
    - "fleet move ignores range on Android" → bug interview → analysis → issue
    - "add a diplomacy ledger" → feature reason + impact → issue
    - "file this as an issue" → classify, then same path
---

# File GitHub issue (facade)

Canonical instructions: [`.agents/skills/file-github-issue/SKILL.md`](../../../.agents/skills/file-github-issue/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
