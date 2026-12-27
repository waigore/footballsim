---
name: create-custom-club
description: |-
  Create, edit, or clone a Footballsim custom club through a guided conversation
  backed by tools/custom_club/club_tool.sh. Explains real game-computed impacts,
  offers 2–3 tailored suggestions when the user is unsure, and verifies the saved
  club through real game load paths before offering to launch the game. Use when
  the user asks to create or build a custom club, edit a saved custom club, clone
  a club, or wants ideas for a new club.

  Examples:
    - "create a custom club" → Guided Wizard with impact explanations and suggestions
    - "make me a quick club called Harbour Rovers" → Quick Create
    - "edit my custom club Redwood Athletic" → Edit Existing
    - "clone Redwood Athletic as Harbour Rovers" → Clone Existing
---

# Create custom club

One job: help the player create, edit, or clone a custom club without hand-writing
JSON. Drive everything through `tools/custom_club/club_tool.sh`, which uses the
game’s own custom club modules, schema, and constraint checks.

Every command prints one JSON object. Check `ok`; on failure show `error` /
`errors` in plain English. Always run commands from the repo root.

## Entry orientation

1. Run `catalog` to load the game’s valid options: statures, formations and role
   lists, style/manager presets, badge patterns, mentalities, levers, press
   triggers, markings, nation codes, competition IDs, palette swatches, and
   defaults. Never invent an option that is not in `catalog`.
2. Run `list` to read saved clubs (id, name, abbreviation, nation, stature, squad
   size, average OVR) and any invalid files.
3. Pick the mode from the user’s request, or ask briefly:
   - **Guided Wizard** (default): walk the 9 stages below, explain impacts, and
     offer suggestions at every unsure step.
   - **Quick Create**: confirm a few headline choices (name, nation, stature,
     colours, formation/style, manager style), fill the rest with game defaults,
     explain the impacts, and still confirm before saving.
   - **Edit/Clone Existing**: choose a saved club from `list`; use
     `init --from <id>` to edit it or `init --clone <id>` to clone it (fresh club
     and player UUIDs; default name gets “(copy)” unless a new name is given).
     Walk only the stages the user wants to change, then re-project downstream.
4. Always pass the same `--draft <path>` to every step. Default is
   `user://custom_club_drafts/draft.json`; give each session a distinct name such
   as `user://custom_club_drafts/<slug>.json`.

## The 9 stages

Place **Tactics & Style before Squad** so a regenerated squad naturally matches the
chosen formation.

| # | Stage | Decide | Tool |
|---|-------|--------|------|
| 1 | Identity | Name, short name, 2–4 letter abbreviation, nickname, city, nation code | `update --set identity/name=…` (same for `short`, `abbr`, `nickname`, `city`, `nation`) |
| 2 | Colours & Crest | Primary, shorts, keeper colour, badge pattern, optional dark/light/text or auto, 0–3 away kits | `update --set colours/…`, `--patch '{"colours":{"away_kits":[…]}}'`, `--auto-colours true\|false` |
| 3 | Stadium | Stadium name and capacity 400–120000 | `update --set stadium/name=…`, `stadium/capacity=…` |
| 4 | Stature & Finances | Stature id from `catalog`; understand how target league scales money | `update --set stature=…` then `preview --competition <id> --clubs <n>` |
| 5 | Tactics & Style | Formation (11 role slots), second formation, style preset or sliders | `update --style <preset>` or `--set tactics/formation=…`, `tactics/style_*=…` |
| 6 | Squad | 24-player default or 18–35 players; ≥2 goalkeepers; unique 1–99 numbers; canonical roles; ages 16–42; heights 160–210; 34 sub-stats | `squad --regenerate --formation <f> --seed <n> …`, `squad --add/--edit/--remove …` |
| 7 | Manager | Name, nation, date of birth, personality preset or mentality/levers/trait/personality sliders | `update --manager <preset>`, `--set manager/…` |
| 8 | Academy | Facilities, coaching, mentoring 1–5 | `update --set academy/facilities=…`, `coaching`, `mentoring` |
| 9 | Review, Save & Verify | Validate, summarise, confirm, save, then verify | `validate`, `save`, then `verify --id <uuid>` |

Stage notes:

- **Tactics & Style before Squad**: `squad --regenerate` reads the draft’s
  formation and stature. Changing formation later does not silently rewrite a
  customised squad; offer `squad --regenerate` and say what it will change.
- **Squad**: use the `players` list from `squad` output for 0-based edit/remove
  indices. Give high-level fields only; the tool synthesises all 34 sub-stats and
  derives OVR, face/keeper stats and date of birth. Never ask the player for 34
  sub-stats.
- **Edit/Clone**: `init --from` or `init --clone` loads a saved club into the
  draft. To edit a saved club after a previous run, start fresh with `init
  --from <id>`.

## Impact elaboration rule

After each stage’s choices, and whenever you jump, skip, or reopen a stage, run
`preview` and explain the concrete game-computed results from the JSON. Use the
target league when known (`--competition <id> --clubs <n>`); otherwise the default
PL preview is fine and should be labelled as a sample.

Explain, in plain English and using the returned numbers:

- `finances.computed`, `finances.envelope`, `finances.in_envelope`: revenue base,
  wage budget, opening cash and reputation, and whether they sit inside the
  league’s seeded envelope.
- `kits.derived_colours`, `kits.home_shirt_shorts_clash`, `kits.crest_secondary`,
  `kits.away_kits[].clashes_home` and `kits.automatic_change_kit`: crest and kit
  colours, clash warnings, and away-kit/automatic change-kit fallback.
- `squad`: depth by position group, OVR range, age spread, formation slots, and
  `groups` vs `formation_groups`.
- `wages`: annual budget, weekly total, share used, and the per-player weekly
  split.
- `manager`: cadence gap (shortest wait between tactical changes), stubbornness
  bar, press trigger/marking, press tier and thresholds, plus the substitution
  style in `profile`.
- `academy`: grades, growth/decline/mentoring multipliers, the five effect rows,
  and how many developing players have a mentor.
- If `valid` is false, mention the validation problem before moving on.

Use `references/sim-impacts.md` for plain-English meanings; do not invent
formulas or numbers that are not in the JSON or reference.

## Unsure-user suggestions rule

At every stage, when the user is unsure, vague, or asks for ideas, proactively
offer **2–3 tailored, context-aware suggestions** grounded in prior choices and
the `catalog`:

- Names, short names and abbreviations that do not collide with saved clubs from
  `list` (or existing shipped clubs).
- Palettes from `catalog.palette_swatches` that keep home shirt and shorts apart
  and suggest likely away-kit choices that do not clash with home.
- Nation choices that match the story or city, and valid formation/role options.
- Stature, style preset, manager preset, stadium size and academy grades that fit
  the player’s ambition.

Give each option a **one-line impact note** (for example, “High press — starts
with high trigger and man marking; presses more but tires, setting the press tier
high”). Let the player pick one or mix them. Do not auto-pick when they are unsure;
in Quick Create, say which defaults you used.

## Jump-back and skip-ahead

The player can return to any stage or skip ahead at any time. Apply changes with
`update` / `squad`, then re-run `validate` and `preview`, and summarise the
downstream effects (for example: capacity changes finances; primary colour changes
derived shades and clash checks; stature changes squad strength and academy
defaults; formation changes role depth and generated squad roles; manager changes
cadence, stubbornness and pressing). When skipping, state the current draft value
being kept.

## Save and mandatory verification gate

1. Run `validate`. If `ok` is false, show the step-grouped errors (and constraint
   breaches) and fix them with the player.
2. Summarise the final club and its key impacts. Ask for **explicit confirmation**
   to save.
3. Run `save`. If it returns `drift_warning` (the club UUID is used by existing
   saved leagues), show the warning and confirm the overwrite before continuing;
   if the player declines, create/clone under a new identity instead.
4. **Mandatory gate:** immediately run
   `tools/custom_club/club_tool.sh verify --id <uuid>`. Only when `verify` returns
   `ok` true may you declare success and offer to launch the desktop game to
   inspect the club in Custom Clubs (use the `launch-game` skill /
   `tools/e2e/launch_game.sh`). Never launch before verification passes.
5. If `verify` fails, quote the exact `errors` and failing stage/predicate names,
   explain them plainly, guide fixes (`update`, `squad`, or `save --out` first),
   and repeat `verify` until it passes. Do not claim success while it fails.

`verify` runs in isolated scratch save/cache folders and must leave no scratch
files; report if `scratch_cleaned` is ever false.

## Never

- Do not hand-edit custom club JSON or bypass `club_tool.sh`.
- Do not claim a saved club is ready without a passing `verify`.
- Do not touch real saves or clear caches; `verify` isolates itself.
- Do not invent catalog values or option ids not returned by `catalog`.

See `references/cli-reference.md` for exact verbs, flags and JSON shapes, and
`references/sim-impacts.md` for field-by-field simulation impacts.
