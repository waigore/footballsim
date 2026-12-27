---
name: create-custom-club
description: |-
  Create, edit, or clone a Footballsim custom club through a guided conversation
  backed by tools/custom_club/club_tool.sh. Explains real game-computed impacts,
  offers 2–3 tailored suggestions when the user is unsure, and verifies the saved
  club through real game load paths before offering to launch the game. Use when
  the user asks to create or build a custom club, edit or clone a saved custom
  club, change a saved club's colours, squad or stature, or wants ideas for a
  new club.

  Examples:
    - "create a custom club" → Guided Wizard with impact explanations and suggestions
    - "build a club with the wizard" → Guided Wizard
    - "make me a quick club called Harbour Rovers" → Quick Create
    - "edit my custom club Redwood Athletic" → Edit/Clone Existing
    - "change my saved club's colours, squad or stature" → Edit/Clone Existing
    - "clone Redwood Athletic as Harbour Rovers" → Edit/Clone Existing
---

# Create custom club

One job: help the player create, edit, or clone a custom club without hand-writing
JSON. Drive everything through `tools/custom_club/club_tool.sh`, which uses the
game’s own custom club modules, schema and constraint checks. The in-game Custom
Clubs editor and every game rule stay unchanged.

Every command prints exactly one JSON object to stdout with at least `ok`, `verb`,
`errors` and `warnings` (plus verb-specific keys). Check `ok` and exit code: `0`
success, `1` failed work, `2` usage error, `3` missing item, `127` Godot not found.
Run every command from the repo root.

## Entry orientation

1. Run `catalog` once to load the game’s valid options from `catalog.data`:
   statures, formations and `canonical_roles`, style/manager presets, patterns,
   mentalities, levers, press triggers, markings, style/personality/academy/finance
   and sub-stat keys, limits, coded nations, competitions, palette swatches, and
   `taken` names/abbrs. Never invent an option that is not in `catalog.data`.
2. Run `list` to read saved clubs (id, name, abbreviation, nation, stature, squad
   size, average OVR, fingerprint) and invalid files.
3. Pick the mode from the request, or ask briefly:
   - **Guided Wizard** (default): walk the 9 stages below, explain impacts, and
     offer suggestions at every unsure step.
   - **Quick Create**: confirm a few headline choices (name, nation, stature,
     colours, formation/style, manager style), fill the rest with game defaults,
     explain the impacts, and still confirm before saving.
   - **Edit/Clone Existing**: choose a saved club from `list`; run
     `init --edit <id>` to edit it or `init --clone <id>` to clone it (fresh club
     and player UUIDs; the default cloned name gets “(copy)” unless `--name` is
     given). Walk only the stages the user wants to change, then re-project
     downstream.

## Working draft

- `init` creates the draft and prints its absolute path in `draft`. The default
  is `user://custom_club_drafts/<club uuid>.json` (never `user://custom_clubs/`).
- Every later draft verb takes the same exact `--draft <path>`. There is no
  implicit “latest draft”; a missing draft file exits `3`.
- `init` refuses to overwrite an existing draft unless `--force` is passed.
- The draft is the single source of truth. Never hand-edit club JSON, and never
  compute a formula in the prompt. Apply every change with `update` or `squad`.
- A successful store `save` deletes the draft. `save --dry-run`, `save --out`
  and failed saves keep it.

## The 9 stages

Present **Tactics & Style before Squad** so a generated squad matches the chosen
formation. (The CLI `validate` groups errors in the editor’s step order: Identity,
Colours, Stadium, Stature, Squad, Style, Manager, Academy, Review.)

| # | Stage | Decide | Tool |
|---|-------|--------|------|
| 1 | Identity | Name, short name, 2–4 letter abbreviation, nickname, city, nation code | `update --set identity.name=…` (same for `short`, `abbr`, `nickname`, `city`, `nation`) |
| 2 | Colours & Crest | Primary, shorts, keeper colour, badge pattern, optional dark/light/text or auto, 0–3 away kits | `update --set colours.…`, `--json '{"colours":{"away_kits":[…]}}'`, `--auto-colours on\|off` |
| 3 | Stadium | Stadium name and capacity 400–120000 | `update --set stadium.name=…`, `stadium.capacity=…` |
| 4 | Stature & Finances | Stature id from `catalog.data.statures`; understand how the target league scales money | `update --set stature=…`, then `preview --competition <id> --clubs <n>` |
| 5 | Tactics & Style | Formation (11 role slots), second formation, style preset or sliders | `update --style-preset <id>` or `--set tactics.formation=…`, `tactics.style_*=…` |
| 6 | Squad | 24-player default or 18–35 players; ≥2 goalkeepers; unique 1–99 numbers; canonical roles; ages 16–42; heights 160–210; 34 sub-stats | `squad --regenerate [--seed <n>]`, `squad --add --name …`, `squad --edit <index> …`, `squad --remove <index>` |
| 7 | Manager | Name, nation, date of birth, personality preset or mentality/levers/trait/personality sliders | `update --manager-preset <id>`, `--set manager.…` |
| 8 | Academy | Facilities, coaching, mentoring 1–5 | `update --set academy.facilities=…`, `coaching`, `mentoring` |
| 9 | Review, Save & Verify | Validate, summarise, confirm, save, then verify | `validate`, `save`, then `verify --id <uuid>` |

Stage notes:

- **Tactics & Style before Squad**: `squad --regenerate` reads the draft’s
  formation and stature. Changing formation later does not silently rewrite a
  customised squad; offer `squad --regenerate` and say what it will change.
- **Squad**: `squad` returns the current `players` list (0-based `index`, id,
  name, number, role, age, OVR) for edit/remove indices. Give high-level fields
  only; the tool synthesises all 34 sub-stats and derives OVR, face/keeper stats
  and date of birth. Never ask the player for 34 sub-stats.
- **Edit/Clone**: `init --edit <id>` or `init --clone <id>` loads a saved club into
  the draft. To edit a saved club again later, start fresh with `init --edit <id>`.

## Impact elaboration rule

After each stage’s choices, and whenever you jump, skip, or reopen a stage, run
`preview --draft <path> --competition <id> --clubs <n>` and quote its real
numbers in plain English. Use the target league when known; otherwise label the
default PL preview as a sample. On `preview` failure (`ok: false`, exit `1`),
show the exact `errors` array and fix the draft before continuing.

Quote these returned values:

- `finances.computed`, `finances.envelope` and `finances.within_envelope`:
  revenue base, wage budget, opening cash and reputation, and whether each sits
  inside the league’s seeded envelope.
- `colours.derived`, `colours.home_clash`, `colours.crest_second`,
  `colours.away_kits[].clashes_with_home` and the Step 2 `warning` text: crest
  and kit colours, clash warnings, and away-kit fallback.
- `squad.count`, `keepers`, `groups` vs `formation_groups`, `average_ovr`,
  `age` (min/max/average), `growth_bands`, and `squad.wages` (`budget`,
  `weekly_total`, `weekly_min`, `weekly_max`, `top_earner`, `by_player`): depth
  against formation needs, age and growth mix, and the weekly wage split.
- `academy.grades`, `growth_multiplier`, `decline_multiplier`,
  `mentor_multiplier`, the player-facing strings `growth_speed`,
  `decline_after_peak`, `new_youth_potential`, `mentor_boost`, and
  `players_with_mentor`: what the academy grades change on the pitch.
- `manager.cadence_seconds`, `stubbornness_bar` and `pressing.press`,
  `press_trigger`, `tier`, `anti_swarm_at_deep_zone`: how quickly the manager
  reacts, how stubborn the line-up is, and the pressing tier.

Use `references/sim-impacts.md` for plain-English meanings; do not invent
formulas or numbers that are not in the JSON or the reference.

## Unsure-user suggestions rule

Whenever the user is unsure or asks for ideas at any stage, offer **2–3 tailored
options** grounded in prior choices:

- Values come from `catalog.data` (statures, formations, presets, nations,
  palette swatches, limits).
- Check every proposed name and abbreviation against `catalog.data.taken` and
  the saved clubs from `list` so there are no collisions and the abbreviation
  matches the 2–4 capital letter rule.
- Apply each candidate to the draft (or a scratch copy of the draft), then run
  `preview` and `validate` on it before offering it. Never offer a candidate that
  fails `validate`/`preview`.
- Give each option a **one-line real-impact note** quoting the preview values above.
- Do not auto-pick when the user is unsure; in Quick Create, state which defaults
  you used.

## Jump-back and skip-ahead

The player can return to any stage or skip ahead at any time. Apply changes with
`update` or `squad`, then re-run `preview` and `validate` and refresh the
downstream summary before continuing (for example: capacity changes finances;
primary colour changes derived shades and clash checks; stature changes squad
strength and academy defaults; formation changes role depth; manager changes
cadence, stubbornness and pressing). When skipping, state the current draft value
being kept.

## Save and mandatory verification gate

1. Run `validate --draft <path>`. If `ok` is false, show the step-grouped errors
   and constraint breaches (`constraints.breaches`) and fix them with the player.
2. Summarise the final club (`summary`) and `validate` result. Ask for **explicit
   confirmation** to save.
3. When editing an existing saved club, run `save --draft <path> --dry-run` first,
   show any save-reference `warnings`, and ask once more before overwriting. If
   the player declines, create or clone under a new identity instead.
4. Call `save --draft <path>`. If it fails, show the exact `errors` and keep the
   draft; do not continue to verify.
5. **Mandatory gate:** always run
   `tools/custom_club/club_tool.sh verify --id <uuid>`. Only when `verify` returns
   `ok: true` may you declare success and offer to launch the desktop game to
   inspect the club in Custom Clubs (use the `launch-game` skill /
   `tools/e2e/launch_game.sh`). Never offer `launch-game` while `verify` fails.
6. If `verify` fails, show the exact `errors`, quote the failing stage
   (`stages.store`, `editor`, `season`, `reload`) or constraint breach, explain
   it plainly, guide fixes (`update`, `squad`, or `save --out`), and re-run
   `save` and `verify` until it passes.

`verify` runs in isolated scratch folders (`user://custom_club_verify_<pid>`) and
must restore the static folders and leave no scratch files (`scratch.removed`
true, `untouched` true). Report if `untouched` is ever false.

## Never

- Do not hand-edit custom club JSON or bypass `club_tool.sh`.
- Do not claim a saved club is ready without a passing `verify`.
- Do not touch real saves or clear caches; `verify` isolates itself.
- Do not invent catalog values or option ids not returned by `catalog`.

See `references/cli-reference.md` for exact verbs, flags, exit codes and JSON
shapes, and `references/sim-impacts.md` for field-by-field simulation impacts.
