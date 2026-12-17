# Accept rewrite (question → work item)

On **every** accept (as-written or revised), replace the issue body with the
work-item template for the chosen type. Do **not** leave Ambiguity / Proposed
design / Required work / For agents in place.

| Type | Template | Title |
|------|----------|-------|
| `enhancement` | [`../../file-github-issue/references/feature-template.md`](../../file-github-issue/references/feature-template.md) | `[Feature] <short capability>` |
| `bug` | [`../../file-github-issue/references/bug-template.md`](../../file-github-issue/references/bug-template.md) | `[Bug] <short symptom>` |

## Field mapping (question → feature)

| From question | Into feature |
|---------------|--------------|
| Summary (+ short Ambiguity if needed) | ## Summary |
| Why this reading / player need | ## Reason |
| Pillars, wiki pages, scope, desktop+mobile, risks, alternatives | ## Impact analysis |
| Proposed design (accepted text) | ## Proposal |
| Required work + player-visible check | ## Acceptance (see mandatory ACs) |
| Formal verification | ## Formal verification (unchanged shape) |
| Wiki pages to edit | ## Wiki follow-up (always for accepted design questions) |
| For agents | Fold into Proposal / Impact analysis / Wiki follow-up — **do not** keep `## For agents` |

Bug path: map Proposed design → Expected / Analysis notes; keep Acceptance + Formal verification + Wiki follow-up the same way.

## Mandatory Acceptance checkboxes

Always include these on accept (order as below). Owner may mark Formal
verification N/A; do **not** drop Design Record / Design Changelog ACs.

```markdown
## Acceptance
- [ ] Add Design Record page(s) and prepend Design Records index + Design Changelog (follow design-record shape)
- [ ] Update wiki Simulation rules / AI pages listed in Wiki follow-up so they match the accepted design
- [ ] Behavior playable on desktop and mobile (or explicitly scoped otherwise); player-visible check: <one sentence>
- [ ] Code / tests: <systems to change, or “none — wiki only”>
```

Plus Formal verification Acceptance bullets when Status is `required`.

## Wiki follow-up

Always present for accepted design questions / elucidate landings:

```markdown
## Wiki follow-up
- Pages: <wiki page titles/URLs from Required work>
- Change needed: <accepted rule summary>
- Design-record shape: `.agents/skills/elucidate-design-agent/references/design-record.md`
- Wiki update: `.agents/skills/elucidate-design-agent/references/wiki-update.md`
```
