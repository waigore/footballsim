# Pull requests

Base rules for opening and landing PRs (humans and agents).

**Tooling:** [`gh`](https://cli.github.com/).  
**Gate docs:** [`requirements.md`](requirements.md) / [`rubric.md`](rubric.md).

## Principles

1. **Small** — one concern; stack PRs; estimate size **before** `gh pr create`.
2. **Use `gh`** — create, inspect, merge via CLI.
3. **Respect checks** — never bypass or force-merge.
4. **Prefer auto-merge** — squash `--auto` when ready.
5. **No auto-close** — never `Fixes`/`Closes`/`Resolves` + `#N` in title/body; cite `Refs #N` / `Links #N` / `Part of #N`. `review-issue-agent` closes ([guard](../.github/workflows/issue-close-guard.yml)).

## PR size (hard gate)

Caps vs `origin/main` (`tools/lint/lint_pr_size.py`): **≤64** files, **≤2880** churn (add+del; skip `*.uid`), **≤80** Tier-1 impacted suites (heavy DB ≥30 s deferred to Tier 2/3).

```bash
python tools/lint/lint_pr_size.py --base origin/main --estimate
```

## Required checks (main)

| Check | Workflow | Meaning |
|-------|----------|---------|
| `changes` | [CI](../.github/workflows/ci.yml) | Path flags; fail closed; skills isolation |
| `pr-metadata` | [PR metadata](../.github/workflows/pr-metadata.yml) | Closing keywords + query-ceiling body |
| `static-lints` | [CI](../.github/workflows/ci.yml) | Diff-local ratchets, purity, E2E manifest, constraints, arch |
| `tests` | [CI](../.github/workflows/ci.yml) | Batched Tier 1 + diff-scoped **80%** patch |
| `e2e-smoke` | [CI](../.github/workflows/ci.yml) | Gates parallel path-scoped `e2e-leg` matrix via `e2e_manifest.toml` |
| `ai-bench-report` | [CI](../.github/workflows/ci.yml) | AI paths: movement bands |
| `ux-vlm` | [CI](../.github/workflows/ci.yml) | Deterministic geometry audit + scoped headless `ui_playtest` |

`compile-check` runs in parallel with `static-lints` and gates `tests`, `e2e-smoke`, and `ux-vlm`.

**Budget:** ≤15 main-PR workflow jobs ([`lint_pr_check_budget.py`](../tools/lint/lint_pr_check_budget.py)). Title/body edits rerun only `pr-metadata`.

**Diff-local PR gates:** Allowlist checks (`lint_typography.py`, `lint_arch.py`, geometry audit) fail only on regressions inside PR-touched files/screens. Nightly Tier 3 ([tier3.yml](../.github/workflows/tier3.yml)) opens an automated shrink-only `chore/ci-ratchet-baselines` PR.

**Trunk gates:** [Tier 2](../.github/workflows/tier2.yml) runs every 4h when `main` changed (batched full suite + 90% + live VLM + change-gated formal/census/E2Es). [Tier 3](../.github/workflows/tier3.yml) runs nightly unconditionally. Failures post to the shared sticky `ci-tier2` + `todo` issue.

### Respecting checks

- `gh pr checks` / `gh pr view --json statusCheckRollup,mergeStateStatus`.
- No merge while required checks fail/pend. No `--admin` overrides.
- Conflicts block merge.

## Workflow with `gh`

```bash
git push -u origin HEAD
gh pr create --title "…" --body "## Summary\n- …\n\n## Test plan\n- [ ] …"
gh pr merge --squash --auto --delete-branch
```

Title/body say **why**; cite `REQ-*`/`RUB-*`. No closing keywords.

## Quick checklist

- [ ] Pillar (`P1`–`P5`) or docs/tooling-only; under size caps
- [ ] Opened with `gh`; no `Fixes`/`Closes`/`Resolves` + `#N`
- [ ] Checks green; squash `--auto` — no bypass
