# Feature issue template

**Title:** `[Feature] <short capability>`

**Labels:** `help wanted`, `enhancement`

```markdown
## Summary
<what the user wants>

## Reason
<why it matters — player need, design gap, UX pain>

## Impact analysis
- Pillars touched: <P1–P5 / REQ-* if known>
- Wiki: <already specified | silent | conflicts — link pages>
- Scope guess: <small | medium | large>
- Desktop + mobile: <both | desktop-first | mobile-first | unknown>
- Dependencies / risks: <…>
- Alternatives considered: <… or “none”>

## Proposal
<concrete behavior the issue is asking for>

## Acceptance
- [ ] Behavior playable on desktop and mobile (or explicitly scoped otherwise)
- [ ] Wiki updated if rules change (only after user confirmed follow-up)

## Formal verification
<!-- Always consider. Confirm with user before Status=required.
     Pure UI/UX with no sim rule/invariant → Status N/A + one-line reason. -->
- Status: <required | N/A — <reason>>
- Domain: <existing | new domain needed: <name> | N/A>
- Predicates / invariants: <ids to add/extend, or prose names if new | N/A>
- Tiers / checks: <oracle | fuzz | Alloy/model | registry lint | N/A>
- Acceptance:
  - [ ] Registry (or equivalent) lists the predicates; prose mirror matches
  - [ ] Named checks exist for the agreed tiers (or deferred with unblocker)
  - [ ] Resolver proves the invariant(s) in CI or documented harness
```

Optional (only after user confirms wiki follow-up):

```markdown
## Wiki follow-up
- Pages: <wiki page titles/URLs>
- Change needed: <new or revised rule summary>
```
