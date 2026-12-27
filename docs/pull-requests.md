# Pull requests

Base rules for opening and landing PRs (humans and agents).

**Tooling:** [`gh`](https://cli.github.com/).  
**Gate docs:** [`requirements.md`](requirements.md) / [`rubric.md`](rubric.md).

## Principles

1. **Small** — one concern; stack PRs; estimate size **before** `gh pr create`.
2. **Use `gh`** — create, inspect, merge via CLI.
3. **Respect checks** — never bypass or force-merge.
4. **Prefer auto-merge** — squash `--auto` when ready.
5. **No auto-close** — never `Fixes`/`Closes`/`Resolves` + `#N` in title/body; cite `Refs #N` / `Links #N` / `Part of #N`. `review-issue-agent` closes. Guard reverts close-as-done on `todo`/`help wanted`/`question`; not planned is allowed ([guard](../.github/workflows/issue-close-guard.yml)).

## PR size (hard gate)

Tier-1 tests **≤8 min** (up to 4 shards, one more per 8 affected suites). Caps vs `origin/main` (`tools/lint/lint_pr_size.py` in `static-lints` + `changes`): **≤64** files, **≤2880** churn (add+del; skip `*.uid`), **≤80** impacted suites (`ALL` fails).

```bash
python tools/lint/lint_pr_size.py --base origin/main --estimate
```

Over cap → do not open: split stacked PRs or remap domains. Judge from the planned paths before coding the whole slice.

## Required checks (main)

**Protect main** (squash; conflict-free PRs may land behind `main`):

| Check | Workflow | Meaning |
|-------|----------|---------|
| `changes` | [CI](../.github/workflows/ci.yml) | Path flags; fail closed; skills isolation |
| `pr-metadata` | [PR metadata](../.github/workflows/pr-metadata.yml) | Closing keywords + query-ceiling body |
| `static-lints` | [CI](../.github/workflows/ci.yml) | Docs/arch/PR-size + constraint CLIs |
| `tests` | [CI](../.github/workflows/ci.yml) | Tier 1 impacted + 80% patch; docs PRs skip |
| `e2e-smoke` | [CI](../.github/workflows/ci.yml) | Import + smoke when e2e paths change |
| `ai-bench-report` | [CI](../.github/workflows/ci.yml) | PR AI paths: hills ≥ baseline; else skip |
| `ux-vlm` | [CI](../.github/workflows/ci.yml) | UI/tool paths: live capture + VLM |

**Budget:** ≤15 main-PR workflow jobs (incl. `automerge`); `tools/lint/lint_pr_check_budget.py`. New constraint domains join `static-lints`.

Code paths: `scenes/`, `scripts/`, `ui/`, `autoload/`, `tests/`, `addons/`, `project.godot`, `icon.svg` (+ `tools/e2e/**`). Skills: `.agents/skills/`, `.cursor/skills/`, `.opencode/skill/`, `.grok/skills/`. Title/body edits rerun only `pr-metadata`.

**UI paths (`ux-vlm`):** `scenes/`, `ui/`, `scripts/ui/`, `assets/ui/`, `fonts/`. Unmapped `scripts/ui` fails. Live PNGs are graded in place (no wiki upload). Cap = catalogue size (37). [Rubrics](https://github.com/waigore/footballsim/wiki/ux-visual-rubrics).

**Tier 2** ([ci-tier2](../.github/workflows/tier2.yml)): **4h** when `main` changed — full + 90% + live UX VLM. Sticky `ci-tier2`+`todo` → fix-tests; skip elucidation.

Budgets ([testing.md](testing.md)): tests ≤8 min; smoke ≤4 min; `ux-vlm` ≤12 min. Squash; [daily prune](../.github/workflows/prune-remote-branches.yml) drops merged leftovers and idle heads.

### Respecting checks

- `gh pr checks` / `gh pr view --json statusCheckRollup,mergeStateStatus`.
- No merge while required checks fail/pend/skip incompletely.
- No `--admin` / overrides. Fix forward; don’t close/reopen to clear red.
- Conflicts block merge.

## Workflow with `gh`

**Before:** branch `feat/…` / `fix/…` / `docs/…`; `lint_pr_size --estimate` green; lints; clean status.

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

- [ ] Pillar (`P1`–`P5`) or docs/tooling-only; under size caps or split
- [ ] Opened with `gh`; no `Fixes`/`Closes`/`Resolves` + `#N`
- [ ] Checks green; no conflicts; squash / `--auto` — no bypass
