# Container issue template

**Title:** `[Feature] <theme> (container)`

**Labels:** `help wanted`+`enhancement` **or** `question` (same mode as the set)

```markdown
## Summary
<1–2 sentences: the feature theme and player-facing outcome>

## Why
<reason / player need>

## Requirement summary
- Functional: <one short paragraph>
- Non-functional: <budgets or “not affected”>
- UX: <surfaces + criticality, or “not affected”>
- Architectural: <intent + proposed locus>
- Algorithmic / schematic: <or “not affected”>

## Sub-issues
Tracked as GitHub sub-issues (created with this container):
- <title — workstream>
- <…>

## Acceptance (theme)
- [ ] Player-visible outcome works on the scoped platforms
- [ ] Sub-issues cover the agreed workstreams
- [ ] Wiki updated if rules change (only after confirmed follow-up)

## Formal verification
<!-- Confirm with owner before Status=required. UI-only theme → N/A. -->
- Status: <required | N/A — <reason>>
- Domain: <existing | new domain needed: <name> | N/A>
- Predicates / invariants: <ids to add/extend, or prose names if new | N/A>
- Tiers / checks: <oracle | fuzz | Alloy/model | registry lint | N/A>
- Acceptance:
  - [ ] Registry (or equivalent) lists the predicates; prose mirror matches
  - [ ] Named checks exist for the agreed tiers (or deferred with unblocker)
  - [ ] Resolver proves the invariant(s) in CI or documented harness

## Impact analysis
- Pillars touched: <P1–P5 / REQ-* if known>
- Wiki: <already specified | silent | conflicts — link pages>
- Scope guess: <medium | large>
- Desktop + mobile: <both | scoped>
- Dependencies / risks: <…>

## For agents
- Skill: capture-requirements
- Ambiguity mode: <help wanted+enhancement | question>
- Related open issues checked: <none or #N…>
```

Optional (only after owner confirms wiki follow-up):

```markdown
## Wiki follow-up
- Pages: <wiki page titles/URLs>
- Change needed: <new or revised rule summary>
```
