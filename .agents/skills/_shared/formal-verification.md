# Formal verification (issue filing)

Propose machine-checkable proof whenever **rules, constraints, or sim
invariants** are in play. Broader than today’s Alloy domains: if an Alloy (or
equivalent) domain **would** apply once brought into being, treat it as in
scope. Pure UI/UX/chrome with no sim rule or invariant → **N/A**.

Model: market stack in [`docs/market-constraints.md`](../../../docs/market-constraints.md)
(registry predicates, tiers A/B/C = runtime oracle / seeded fuzz / Alloy). New
domains may need registry + prose mirror + checker + model + oracle stubs.

## When

| Situation | Action |
|-----------|--------|
| Rules, constraints, or sim invariants involved | **Always offer** a formal-verification proposal |
| Pure UI/UX / chrome; no sim rule or invariant | Mark **N/A** (one line why); no gate ask |
| Unclear | Ask once whether invariants are in play |

## Gate (interactive skills)

Like the wiki gate: draft the proposal in chat, **confirm with the owner**
before putting `## Formal verification` on the issue (or pack). If they
decline: omit the section (or record N/A + reason); still file.

Autonomous `question` filing ([`elucidate-design-agent`](../elucidate-design-agent/SKILL.md)):
include the proposal in Required work when rules/constraints apply — no mid-run
ask; owner can trim on accept via clarify-github-issue (accept rewrites onto the
feature/bug template and keeps Formal verification there).

## Issue body shape

```markdown
## Formal verification
- Status: <required | N/A — <one-line reason>>
- Domain: <existing domain (e.g. market) | new domain needed: <name> | N/A>
- Predicates / invariants: <ids to add/extend, or prose names if new>
- Tiers / checks: <oracle | fuzz | Alloy/model | registry lint — or N/A>
- Acceptance:
  - [ ] Registry (or equivalent) lists the predicates; prose mirror matches
  - [ ] Named checks exist for the agreed tiers (or deferred with unblocker)
  - [ ] Resolver proves the invariant(s) in CI or documented harness
```

Human-facing text above stays plain English; put predicate IDs / paths in
`## For agents` when needed.

## Resolver / reviewer

If the section is **required** (not N/A): treat every checkbox and predicate
requirement as a **must-do** task before `resolved`. Review fails if those
tasks are missing or unproven.
