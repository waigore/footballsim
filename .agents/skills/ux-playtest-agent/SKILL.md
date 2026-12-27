---
name: ux-playtest-agent
description: |-
  Autonomously playtest Footballsim on desktop against the locked surface
  checklist (catalogue ids): live league-loop session with ≥1 match to full
  time; wiki Evidence must include a Coverage table with proof stills per id;
  file GitHub issues with links — no code fixes. Ask the user only on true
  blockers. Use when the user asks for a UX playtest, UI bug hunt via the
  real game, or when the daily orc schedule runs this agent.

  Examples:
    - daily 1am dispatch → launch game, checklist playtest, wiki evidence, file issues, stop
    - "UX playtest the menus and a match" → same interactive path + Coverage table
    - "playtest and file what you find" → full autonomy; no draft confirm
---

# UX playtest agent

One **desktop UX playtest** per run. Deliverable: a wiki Evidence run page with
a filled **Coverage** table (proof against
[`references/checklist.md`](references/checklist.md)) plus zero or more GitHub
issues (`help wanted` + `bug` or `enhancement`). Do **not** fix code, open PRs, or edit
Simulation rules.

## Scope (locked)

| Item | Rule |
|------|------|
| Platform | Desktop only |
| How | Interact with the **live** game (keyboard/mouse into the Godot window) |
| Surfaces | Visit every id in [`references/checklist.md`](references/checklist.md) (Tier A always; Tier B if door present; Tier C only if already reachable) |
| Session | One league-loop session ending with **≥1 match** simulated in-client **to full time** |
| Evidence | Wiki run page **must** include Coverage + stills keyed to checklist ids; issues **link** it |
| Legibility | Non-match Tier A/B chrome at two window sizes; match HUD sizing is not a finding |
| Out of scope | Code fixes, PRs, wiki rule edits, pure sim “wrong score” unless it shows as UX |

Highlights mode + speed keys are fine so wall-clock stays reasonable. Do not
require simulating every Premier League fixture unless the product exposes a
batch league-sim UX.

## Sources

| Source | Role |
|--------|------|
| [`references/checklist.md`](references/checklist.md) | **Surface SoT** — what to visit; Coverage rows |
| [`launch-game`](../launch-game/SKILL.md) | Keep Godot alive after the agent shell exits |
| [`references/playbook.md`](references/playbook.md) | Launch, xdotool, screenshots, optional ffmpeg |
| [`references/evidence.md`](references/evidence.md) | Wiki Evidence hierarchy + Coverage template |
| [`references/issue-body.md`](references/issue-body.md) | Issue title/body shapes |
| [`../file-github-issue/SKILL.md`](../file-github-issue/SKILL.md) | Labels + `gh issue create` pattern (skip interview) |
| [`../_shared/plain-english.md`](../_shared/plain-english.md) | Human-facing wording |
| Product README / in-game HUD | Controls and chrome |

**Not this agent:** elucidating a filed `help wanted` or wiki ambiguity → [`elucidate-design-agent`](../elucidate-design-agent/SKILL.md);
implementing an elucidated `todo` → [`resolve-issue-agent`](../resolve-issue-agent/SKILL.md);
human bug report interview → [`file-github-issue`](../file-github-issue/SKILL.md).

## Workflow

```text
- [ ] 1. Orient + launch
- [ ] 2. Interactive playtest (checklist.md Tier A → B → optional C + ≥1 match to FT)
- [ ] 3. Capture evidence per checklist id + each finding
- [ ] 4. Wiki Evidence run page with Coverage table
- [ ] 5. De-dupe + file issues (autonomous)
- [ ] 6. Stop and report
```

### 1. Orient + launch

Sync context on current `main` (commit SHA). Follow [`launch-game`](../launch-game/SKILL.md)
so the window stays up. Prefer a clean session (`--restart` if a stale instance
blocks input).

### 2. Interactive playtest

Drive the **actual** window per [`references/playbook.md`](references/playbook.md).
Follow [`references/checklist.md`](references/checklist.md) in order:

1. **Tier A shell** — main menu, settings, quit confirm (dismiss), new-league glance, load-league glance, open/continue season  
2. **Tier A league panel** — every always-on nav row + transfers→news; europe when door shown  
3. **Tier B** — cups / CONMEBOL only when their nav doors are present  
4. **Encyclopedia** — ≥1 team + ≥1 player page  
5. **Match loop** — fixture picker → pre-match → kick off → HUD + HUD-hidden once → **full time** → match report  
6. **Tier C** — podium / deal / job detail / stage-draw only if already reachable  
7. Note UX bugs, visual inconsistencies, confusing copy/layout, dead controls, contrast/overlap, and enhancement ideas

**Judge by looking at the screen** (Read captured PNGs). Do not treat headless
`tools/sim/sim_round.gd` as the playtest.

### 2b. Legibility pass (non-match chrome)

For every non-match Tier A/B id visited, capture **twice** (default + large
window — [`references/playbook.md`](references/playbook.md)) and judge:

- Captions, hints and secondary copy read comfortably at a normal desktop
  distance; nothing is a hairline.
- Growing the window enlarges the type and chrome; it must not leave fixed-size
  text on a large sheet.
- Text stays inside its panels and rows at both sizes (no clipping, no overlap).
- Scope is the **tightened `RUB-P1-07`** and the wiki Design Record for non-match
  type legibility. The match overlay's own sizing is **not** in scope: never file
  a finding that asks the broadcast HUD to grow.

A failing finding names the checklist id, the window size, and what looked small —
screenshot proof from both sizes belongs on the run page.

### 3. Capture evidence

- **Coverage proof:** ≥1 still per visited checklist id (two sizes for non-match
  legibility ids). Name files with the id, e.g. `ux-YYYYMMDD-league-hub-1600.png`.
- **Findings:** extra still (or ≤20s clip if motion-only) per F-item.
Prefer stills. Stage files for the wiki clone.

### 4. Wiki Evidence run page

Clone `waigore/footballsim.wiki`, write `evidence/ux-playtest-YYYYMMDD.md` +
images, update Evidence home, push. The run page **must** include the
**Coverage** table from [`references/evidence.md`](references/evidence.md) —
one row per checklist Tier A id, plus Tier B rows (`visited` or `n/a — door
hidden`). A run without Coverage is incomplete; do not stop until it is pushed.

### 5. De-dupe + file issues

Search open issues for the same symptom. If a clear duplicate exists: comment
on it with the Evidence link (and finding id); do not open a second issue.
Otherwise create one issue per distinct finding using
[`references/issue-body.md`](references/issue-body.md) — include the Evidence
URL and checklist id when known. Labels: `help wanted` + `bug` (bugs/inconsistencies)
or `help wanted` + `enhancement`.

No human confirm. Plain English titles/bodies.

### 6. Stop and report

List: Evidence page URL, Coverage summary (visited / n/a counts), issue URLs
(or “none — no new UX issues”), match(es) played, commit SHA. Quit or leave the
game; do not babysit fixes.

## Done when

- Every Tier A checklist id visited live; Tier B marked visited or `n/a — door hidden`
- Coverage table on the wiki run page links (or embeds) proof stills per id
- Non-match visited surfaces judged at two window sizes (`RUB-P1-07`); match HUD size not filed
- ≥1 match played to FT with `match-report` captured
- Wiki run page published (even if zero findings — note a clean pass + full Coverage)
- New issues filed or duplicates commented with evidence links
- No game code or Simulation-rules wiki edits
