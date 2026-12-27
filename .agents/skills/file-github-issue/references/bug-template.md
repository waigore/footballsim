# Bug issue template

**Title:** `[Bug] <short symptom>`

**Labels:** `help wanted`, `bug`

```markdown
## Summary
<1–2 sentences>

## Platform
<!-- Include this section only when the user stated platform or it is clearly relevant.
     Otherwise omit entirely (assumed all platforms). -->
- OS / build: <desktop Windows | desktop macOS | desktop Linux | Android | iOS>
- How run: <editor | exported build | debug APK | other>
- Version / commit: <git SHA or “main @ <date>” if known>

## Map seed
<!-- Include only when the user provided a seed and it helps repro (layout / generation).
     Otherwise omit entirely. -->
- Seed: <int>

## Steps to reproduce
1. …
2. …

## Expected
<what should happen; cite wiki page/section if known>

## Actual
<what happened>

## Analysis
- Likely locus: <scene/script/area or “unknown”>
- Wiki alignment: <matches rules | conflicts with rules | rules silent>
- Severity: <blocker | major | minor | polish>
- Notes: <repro confidence, related code/PRs>

## Acceptance
- [ ] Expected behavior restored (or clarified via wiki if rules were wrong)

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
- Change needed: <conflict fix or new rule summary>
```
