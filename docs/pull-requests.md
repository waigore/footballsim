# Pull requests

Base rules for opening and landing PRs (humans and agents).

**Tooling:** [`gh`](https://cli.github.com/).  
**Gate docs:** [`requirements.md`](requirements.md) / [`rubric.md`](rubric.md).

## Principles

1. **Small** — one concern; stack PRs over mixed work.
2. **Use `gh`** — create, inspect, merge via CLI.
3. **Respect checks** — never bypass or force-merge.
4. **Prefer auto-merge** — squash `--auto` when ready.
5. **No auto-close** — never put GitHub closing keywords (`Fixes`/`Closes`/`Resolves` + `#N`) in the PR **title or body**; cite `Refs #N` / `Links #N` / `Part of #N`. `review-issue-agent` closes. No Development sidebar auto-close link.

## Required checks (main)

**Protect main** (strict: branch up to date with `main`):

| Check | Workflow | Meaning |
|-------|----------|---------|
| `static-lints` | [CI](../.github/workflows/ci.yml) | Docs/comments/tools/arch/data-ids/skills + closing keywords; ≤15 PR-check budget |
| `constraints-lint` | [CI](../.github/workflows/ci.yml) | All domain constraint CLIs in parallel + cross-domain pass |
| `tests` | [CI](../.github/workflows/ci.yml) | Tier 1 impacted + 80% patch; no-op without code; `main` push skips |
| `build` | [CI](../.github/workflows/ci.yml) | Headless import/compile; else no-op |
| `e2e-smoke` | [CI](../.github/workflows/ci.yml) | Needs `build`; smoke when present; else no-op |
| `ai-bench-report` | [CI](../.github/workflows/ci.yml) | PR AI paths: hills ≥ baseline; else no-op |
| `ux-vlm` | [CI](../.github/workflows/ci.yml) | UI paths: completeness; live capture; Evidence SHA-256; VLM |

**Budget:** main-targeted `pull_request` workflows may declare **≤15** top-level jobs total (incl. `automerge`). New constraint domains join `constraints-lint` — never a new PR job. Enforced by `tools/lint/lint_pr_check_budget.py`.

Code paths: `scenes/`, `scripts/`, `ui/`, `autoload/`, `tests/`, `addons/`, `project.godot`, `icon.svg` (+ `tools/e2e/e2e_smoke.gd`, `tools/smoke/**`). Skills: `.agents/skills/`, `.cursor/skills/`, `.opencode/skill/`, `.grok/skills/`. Docs-only / skills-only OK.

**UI paths (`ux-vlm`):** `scenes/`, `ui/`, `scripts/ui/`, `assets/ui/`, `fonts/`. Unmapped `scripts/ui` → fail (t1+t2). Evidence URL per screen (`screen_id` in path; ≠ `baseline_url`; SHA-256 = `shots/ux_vlm/<id>.png`):

```markdown
## UX screenshots
| screen | url |
|--------|-----|
| new-league | https://raw.githubusercontent.com/wiki/waigore/footballsim/evidence/images/ux-prN-new-league.png |
```

Upload CI `ux-vlm-shots` to wiki. Missing/hash/VLM fail → fail. [Rubrics](https://github.com/waigore/footballsim/wiki/ux-visual-rubrics); `tools/ux_vlm/`.

**Tier 2** ([ci-tier2](../.github/workflows/tier2.yml)): **8h** — full + 90% + live UX VLM. Sticky `ci-tier2`+`todo` → fix-tests.

Budgets ([testing.md](testing.md)): tests ≤5 min; smoke ≤4 min; `ux-vlm` ≤12 min. Squash; delete branches.

### Respecting checks

- `gh pr checks` / `gh pr view --json statusCheckRollup,mergeStateStatus`.
- No merge while required checks fail/pend/skip incompletely.
- No `--admin` / overrides. Fix forward; don’t close/reopen to clear red.
- Keep the branch current with `main`.

## Workflow with `gh`

**Before:** up-to-date `main`; branch `feat/…` / `fix/…` / `docs/…`; lints; clean status.

**Create:**

```bash
git push -u origin HEAD
gh pr create --title "…" --body "$(cat <<'EOF'
## Summary
- …

## Test plan
- [ ] …

EOF
)"
```

Title/body say **why**; cite `REQ-*`/`RUB-*`. No closing keywords.

**While open:** `gh pr checks` · `gh pr view` · `gh pr comment`. Avoid force-push on shared drafts.

**Merge:** squash auto-merge ([Automerge](../.github/workflows/automerge.yml)):

```bash
gh pr merge --squash --auto --delete-branch
```

Never merge to `main` outside a PR that satisfied the ruleset checks.

## Quick checklist

- [ ] Maps to a pillar (`P1`–`P5`) or is docs/tooling-only
- [ ] Opened with `gh`; no `Fixes`/`Closes`/`Resolves` + `#N`
- [ ] Checks green (`static-lints`, `constraints-lint`, `ux-vlm` as needed)
- [ ] Branch current; squash / `--auto` — no bypass
