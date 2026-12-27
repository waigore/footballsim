# Work-item template (elucidate design)

**Default (new wiki-gap issue):** feature template + labels `todo`, `enhancement`.

**Intake rewrite (`help wanted` or cited `question`):** feature or bug template;
labels `todo` + `enhancement` or `bug`; remove `help wanted` and/or `question`.

| Type | Template | Title |
|------|----------|-------|
| `enhancement` (default) | [`../../file-github-issue/references/feature-template.md`](../../file-github-issue/references/feature-template.md) | `[Feature] <short capability>` |
| `bug` | [`../../file-github-issue/references/bug-template.md`](../../file-github-issue/references/bug-template.md) | `[Bug] <short symptom>` |

Do **not** use the old Ambiguity / Proposed design / Required work / For agents
question shape. Land the precise design in **Proposal** (feature) or
**Expected** / **Analysis** (bug).

## UX layouts

Always present after Proposal / Expected. Shape:
[`ux-layouts.md`](ux-layouts.md).

```markdown
## UX layouts
- Surfaces: <names, or N/A>
- Platforms: <desktop + mobile notes, or N/A>
<!-- ASCII diagrams per surface when UX is impacted; else: N/A — <reason> -->
```

When UX is impacted, include one fenced `text` diagram per affected surface.
When not: a single `N/A — <one-line reason>` line (no empty section).

## Mandatory Acceptance checkboxes

Always include (order as below). Owner may mark Formal verification N/A; do
**not** drop Design Record / Design Changelog ACs. Full mapping:
[`../../clarify-github-issue/references/accept-rewrite.md`](../../clarify-github-issue/references/accept-rewrite.md).

```markdown
## Acceptance
- [ ] Add Design Record page(s) and prepend Design Records index + Design Changelog (follow design-record shape)
- [ ] Update wiki Simulation rules / AI pages listed in Wiki follow-up so they match the accepted design
- [ ] Behavior playable on desktop and mobile (or explicitly scoped otherwise); player-visible check: <one sentence>
- [ ] UI matches UX layouts on this issue (or N/A — no UX impact)
- [ ] Code / tests: <systems to change, or “none — wiki only”>
```

Plus Formal verification Acceptance bullets when Status is `required`.

## Wiki follow-up

Always present for elucidate landings:

```markdown
## Wiki follow-up
- Pages: <wiki page titles/URLs>
- Change needed: <accepted rule summary>
- Design-record shape: `.agents/skills/elucidate-design-agent/references/design-record.md`
- Wiki update: `.agents/skills/elucidate-design-agent/references/wiki-update.md`
```

## Formal verification

Same shape as [`../../_shared/formal-verification.md`](../../_shared/formal-verification.md).
Almost always `required` for rules/AI ambiguity; N/A only if no sim invariant.

## Field hints (ambiguity → work item)

| Design material | Into feature | Into bug |
|-----------------|--------------|----------|
| What was unclear | ## Summary / ## Reason | ## Summary / ## Actual |
| Precise reading | ## Proposal | ## Expected (+ Analysis notes) |
| Why this reading (P5) | ## Reason / Impact analysis | ## Analysis |
| Screen / panel layouts (if UX) | ## UX layouts | ## UX layouts |
| Follow-through | ## Acceptance + Wiki follow-up | same |

Do not allocate a live `DR-…` ID here (resolver allocates on implement).
Describe the intended record title/theme only if helpful.
