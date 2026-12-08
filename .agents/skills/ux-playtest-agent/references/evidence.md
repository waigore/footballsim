# UX playtest wiki evidence

Screenshots (and short clips when needed) live in the **GitHub wiki**, not the game repo.
Coverage proof is mandatory: the run page must map
[`checklist.md`](checklist.md) ids to stills.

## Hierarchy

| Page | Wiki slug / file | Role |
|------|------------------|------|
| Home | [`Evidence`](https://github.com/waigore/footballsim/wiki/Evidence) · `Evidence.md` | Index |
| Per run | `evidence/ux-playtest-YYYYMMDD` · `evidence/ux-playtest-YYYYMMDD.md` | One daily playtest report |

Link each new run from the Evidence home table. Create `Evidence.md` if missing.

## Clone / push

```bash
OWNER=waigore
REPO=footballsim
WIKI_DIR=$(mktemp -d)/wiki
gh repo clone "$OWNER/$REPO.wiki" "$WIKI_DIR" -- --depth 20
# mkdir -p evidence/images; edit Evidence.md + evidence/ux-playtest-YYYYMMDD.md
cd "$WIKI_DIR"
git add -A
git commit -m "$(cat <<'EOF'
UX playtest evidence YYYY-MM-DD.

EOF
)"
git push origin HEAD
```

Do not force-push the wiki. On non-fast-forward: `git pull --rebase` and retry.

## Run page skeleton (`evidence/ux-playtest-YYYYMMDD.md`)

```markdown
# UX playtest — YYYY-MM-DD

- Platform: desktop Linux (or host OS)
- Commit / branch: <SHA or main @ date>
- Checklist: [.agents/skills/ux-playtest-agent/references/checklist.md](https://github.com/waigore/footballsim/blob/main/.agents/skills/ux-playtest-agent/references/checklist.md)
- Match(es) to FT: <e.g. ARS vs LIV>

## Coverage

Tier A — every row required. Status: `visited` | incomplete.
Tier B — `visited` | `n/a — door hidden`.

| id | Status | Proof (default) | Proof (large, non-match) | Notes |
|----|--------|-----------------|--------------------------|-------|
| main-menu | visited | ![…](images/ux-YYYYMMDD-main-menu-1600.png) | ![…](images/ux-YYYYMMDD-main-menu-2560.png) | |
| settings | visited | … | … | |
| quit-confirm | visited | … | … | dismissed |
| new-league | visited | … | … | glance only |
| load-league | visited | … | … | glance only |
| league-hub | visited | … | … | |
| league-table | visited | … | … | |
| league-calendar | visited | … | … | |
| league-stats | visited | … | … | |
| league-system | visited | … | … | |
| league-interest | visited | … | … | |
| league-europe | visited \| n/a — door hidden | … | … | |
| league-transfers | visited | … | … | |
| league-news | visited | … | … | via transfers |
| league-jobs | visited | … | … | |
| encyclopedia | visited | … | … | team X; player Y |
| fixture-picker | visited | … | … | |
| pre-match | visited | … | _(match flow — one size OK)_ | |
| match-hud | visited | … | _(overlay — one size OK)_ | |
| match-hud-hidden | visited | … | _(overlay — one size OK)_ | |
| match-report | visited | … | … | after FT |
| league-cups | visited \| n/a — door hidden | … | … | Tier B |
| league-conmebol | visited \| n/a — door hidden | … | … | Tier B |
| league-podium | visited \| n/a — not reachable | … | … | Tier C optional |

Incomplete Coverage (missing Tier A still, or Tier B row omitted) = failed run;
fix before filing “clean pass”.

## Findings

### F1 — <short title>
- Checklist id: <id or n/a>
- Issue: https://github.com/waigore/footballsim/issues/N  (or “not filed — duplicate of #M”)
- Kind: bug | inconsistency | enhancement
- Screenshots:
  ![desc](images/ux-YYYYMMDD-f1-a.png)

### F2 — …
```

Store binaries under `evidence/images/` (e.g. `ux-YYYYMMDD-<id>-1600.png`). Prefer relative image links.

## Evidence home row

| Run | Page | Issues |
|-----|------|--------|
| YYYY-MM-DD | [evidence/ux-playtest-YYYYMMDD](evidence/ux-playtest-YYYYMMDD) | #N, #M |

## Rules

- Wiki is the home for visuals; each GitHub issue **links** the run page (and finding section when useful).
- Coverage table is required even on a clean pass (zero findings).
- One calendar day → one run page (update in place if the same day re-runs).
- Do not leave large binaries only in the game repo or only in issue comments.
