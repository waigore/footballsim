# Question issue template (residual queue)

**Title:** plain English, e.g. `Clarify <theme>: <short ambiguity>`

**Labels:** `question` only

Incoming shape for leftover `question` issues (elucidate no longer files these by
default). On accept, rewrite via [`accept-rewrite.md`](accept-rewrite.md).

```markdown
## Summary
<1–2 sentences: what is unclear and why it matters to the player>

## Ambiguity
<what is unclear, contradictory, or missing — cite wiki pages/sections in plain words>

## Proposed design
<precise rule or AI behavior a product owner can accept or reject>

## Why this reading
<player-facing rationale; prefer clarity and agency. Keep short.>

## UX layouts
<!-- Required when player-visible UX changes; else N/A — <reason>.
     Shape: .agents/skills/elucidate-design-agent/references/ux-layouts.md -->
- Surfaces: <names, or N/A>
- Platforms: <desktop + mobile notes, or N/A>

## Required work (after accept)
- [ ] Add Design Record page(s) and prepend Design Records index + Design Changelog (follow design-record shape)
- [ ] Update wiki Simulation rules / AI pages listed below so they match the accepted design
- [ ] Wiki pages to edit: <page titles>
- [ ] Code / tests: <systems to change, or “none — wiki only”>
- [ ] Player-visible check: <one sentence acceptance>

## Formal verification
<!-- Almost always required for rules/AI ambiguity. N/A only if no sim invariant. -->
- Status: <required | N/A — <reason>>
- Domain: <existing | new domain needed: <name> | N/A>
- Predicates / invariants: <ids to add/extend, or prose names if new | N/A>
- Tiers / checks: <oracle | fuzz | Alloy/model | registry lint | N/A>
- Acceptance:
  - [ ] Registry (or equivalent) lists the predicates; prose mirror matches
  - [ ] Named checks exist for the agreed tiers (or deferred with unblocker)
  - [ ] Resolver proves the invariant(s) in CI or documented harness

## For agents
- Theme: <one theme>
- Pillars: P5 (and others if touched)
- REQ / RUB (if known): <ids or none>
- Design-record shape: `.agents/skills/elucidate-design-agent/references/design-record.md`
- Wiki update: `.agents/skills/elucidate-design-agent/references/wiki-update.md`
- Formal verification: `.agents/skills/_shared/formal-verification.md`
- Related open issues checked: <none or #N…>
```

Do not allocate a live `DR-…` ID in the proposal (resolver allocates on accept/implement). Describe the intended record title/theme only if helpful.
