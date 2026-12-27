# club_tool.sh CLI reference

Run from the repo root:

```bash
tools/custom_club/club_tool.sh <verb> [flags...]
```

The launcher finds Godot (`GODOT_BIN` / `GODOT_APP` / `PATH`), imports the
headless project cache once when it is missing or stale, and runs
`res://tools/custom_club/cli.gd`.

- **Stdout** is exactly one JSON object (engine banners stay out of stdout).
- **Exit code** is `0` when `ok` is `true`, otherwise `1`.
- **Flags** accept `--key value` or `--key=value`. Repeated flags collect into an
  ordered list (use repeatedly for `--set` / `--patch`). A bare flag becomes `"1"`.
  Boolean flags accept `1/true/yes/on` and `0/false/no/off`.

## Common conventions

- `--draft <path>` selects the working draft JSON; default
  `user://custom_club_drafts/draft.json`. Relative names are placed under
  `user://custom_club_drafts/`.
- `--full` includes the raw working club in the response (`init`, `update`,
  `squad` add `club`; `save` adds `club_full`).
- `--set <path>=<value>` writes one nested value into the draft. Paths use `/`
  and numeric indices for arrays (for example `players/0/name=Alex`,
  `colours/primary=#1d428a`, `academy/facilities=4`). Values are parsed as JSON
  (`true`, `false`, numbers, quoted strings, objects/arrays) or left as text.
  Quote numeric strings as JSON, e.g. `--set 'identity/nickname="123"'`.
  `abbr` and `nation` values are uppercased automatically. Intermediate path
  segments must already exist.
- `--patch <json-object>` deep-merges an object into the draft (collections such
  as `colours.away_kits` and `manager.levers` are easiest this way).
- Errors return `{"ok":false,"verb":"<verb>","error":"..."}` (plus `draft`,
  `errors`, `steps` where relevant).

## Verbs

### `catalog`

No flags. Returns game data straight from the canonical modules:

```json
{
  "ok": true,
  "statures": [{"id","label","capacity","strength","academy","revenue_scale"}],
  "formations": [{"id","roles":["GK",...],"positions":[{"role","x","y"}]}],
  "presets": [{"id","label","formation","mentality","levers","trait","style","personality","press_trigger?","marking?"}],
  "badge_patterns": ["solid","halves","stripes","hoops","sash"],
  "mentalities": ["cautious","balanced","positive"],
  "levers": [{"id","label","effect"}],
  "press_triggers": ["standard","high"],
  "markings": ["zonal","man"],
  "style_keys": [...], "personality_keys": [...], "academy_keys": [...], "finance_keys": [...],
  "nation_codes": [{"code","name"}],
  "competitions": [{"id","name","short_name","kind"}],
  "palette_swatches": ["#c8102e", ...],
  "defaults": {"stature","formation","preset","colours","manager_name","nation"},
  "warning?": "..."
}
```

### `list`

No flags. Lists saved clubs in `user://custom_clubs/` plus invalid files:

```json
{
  "ok": true,
  "clubs": [{"id","name","abbr","nation","stature","squad_size","avg_ovr","fingerprint","path","legacy_finance_overrides"}],
  "invalid": [{"file","path","errors":["..."]}],
  "count": 0
}
```

### `init`

Flags: `--draft`, `--name`, `--stature`, `--nation`, `--seed`, `--from <saved-id>`,
`--clone <saved-id>`, `--full`.

- Create: `CustomClubDefaults.build()` with the given name/stature/nation/seed.
- Edit: `--from <id>` loads a saved club into the draft with its original id.
- Clone: `--clone <id>` loads the saved club, assigns fresh club and player UUIDs,
  changes the default name to `<name> (copy)`, or uses `--name <new>` when given.
- `--name` overrides the identity name in any mode.

```json
{
  "ok": true, "mode": "create|edit|clone", "source_id": "",
  "draft": "user://...", "id": "<uuid>",
  "summary": {"id","format","version","name","short","abbr","nickname","city","nation","nation_label",
              "stature","stature_label","stadium":{"name","capacity"},"formation","second_formation",
              "manager":{"name","nation","mentality","trait"},
              "colours":{"primary","shorts","gk","pattern"},
              "squad_seed","squad":{"count","keepers","average_ovr","average_age"}},
  "players": [{"index","id","name","number","role","pos","age","nationality","height","ovr","potential?","date_of_birth","sub_stat_count"}],
  "club?": {}
}
```

### `update`

Flags: `--draft`, `--set`, `--patch`, `--style <preset-id>`,
`--manager <preset-id>`, `--auto-colours true|false`, `--full`.

Applies sets, then patches, then style preset (style sliders + preset formation),
manager preset (personality/mentality/levers/trait and optional press/marking),
then auto-colours. `--auto-colours false` writes explicit dark/light/text;
`true` removes them so the game derives shades. Requires at least one change.

```json
{
  "ok": true, "draft": "user://...", "changed": ["identity/nickname","style:high_press", ...],
  "summary": {"...": "same shape as init.summary"},
  "validation": {"ok": true, "errors": []},
  "club?": {}
}
```

### `squad`

Flags: `--draft`; exactly one action (or none to list the current squad):

- `--regenerate` with `--formation <id>`, `--seed <n>`, `--nation <code>`,
  `--stature <id>`, `--strength <45-92>`. Updates those draft fields when given,
  then rebuilds players at the target strength.
- `--add` with high-level fields: `--name`, `--number` (default next free 1–99),
  `--role` (canonical, default `CB`), `--age` (16–42, default 21), `--nationality`
  (known nationality or code; defaults to the club nation), `--height` (160–210,
  default 182), `--ovr` (1–99, default stature strength), optional `--potential`
  (1–99), optional `--subs '<json-object>'` (sub-stat overrides merged onto
  synthesised sub-stats; unknown keys or values outside 1–99 are refused).
- `--edit <index>` with any of the add fields (only the supplied fields change;
  changing `ovr`, `subs` or `role` re-derives stats via `FCRatings`; changing
  `age` keeps the birth month/day and updates the year).
- `--remove <index>` (refused below the 18-player minimum or if it breaks squad
  validation).

The tool synthesises all 34 sub-stats and derives OVR, face/keeper stats, `pos`
and date of birth. Invalid player operations return `ok:false` with `errors` and
leave the draft unchanged.

```json
{
  "ok": true, "draft": "user://...", "action": "summary|regenerate|add|edit|remove",
  "players": [{"index","id","name","number","role","pos","age","nationality","height","ovr","potential?","date_of_birth","sub_stat_count"}],
  "squad": {"count","keepers","groups":{"GK","DEF","MID","ATT"},"average_ovr","min_ovr","max_ovr",
            "average_age","min_age","max_age"},
  "validation": {"ok": true, "errors": []},
  "index?": 0, "player?": {}, "removed?": {}, "strength?": 74, "seed?": 777,
  "club?": {}
}
```

### `preview`

Flags: `--draft`, `--competition <id>` (default `PL`), `--clubs <n>` (default the
league template’s club count, normally 20).

```json
{
  "ok": true, "draft": "user://...", "valid": true,
  "club": {"...": "init.summary shape"},
  "target": {"competition_id","clubs","capacity_range":[lo,hi],"capacity_used"},
  "finances": {
    "computed": {"cash","revenue_base","wage_budget","reputation"},
    "envelope": {"cash":[lo,hi],"revenue_base":[lo,hi],"wage_budget":[lo,hi],"reputation":[lo,hi]},
    "in_envelope": {"cash":true,"revenue_base":true,"wage_budget":true,"reputation":true},
    "revenue_scale": 1.0
  },
  "kits": {
    "derived_colours": {"color","color_dark","color_light","shorts","gk_color","text_color"},
    "home_shirt_shorts_clash": false,
    "crest_secondary": "#ffffff",
    "away_kits": [{"index","shirt","shorts","pattern","clashes_home"}],
    "away_kit_count": 0, "automatic_change_kit": true
  },
  "squad": {"count","keepers","groups","average_ovr","min_ovr","max_ovr","average_age","min_age","max_age",
            "formation","formation_groups"},
  "wages": {"budget","weekly_total","weekly_average","weekly_min","weekly_max","annual_total",
            "budget_used_share","allocation":[{"index","id","name","ovr","weekly"}]},
  "academy": {
    "grades": {"facilities","coaching","mentoring"},
    "multipliers": {"growth_env","decline_env","mentor_boost","baseline_growth_env","baseline_decline_env","baseline_mentor"},
    "effects": [{"label","value"}],
    "players_with_mentor": {"mentored","developing","text"}
  },
  "manager": {
    "profile": {"reactive","stubborn","risk","patience","sub_style","levers","formation","mentality","trait","press_trigger?","marking?"},
    "mentality","trait","levers",
    "cadence_gap_seconds","cadence_gap_minutes",
    "cadence_rule": {"min_gap_seconds","neutral_patience","span"},
    "stubbornness_bar","press_value","press_tier":"high|low|standard",
    "press_trigger":"high|standard","marking":"man|zonal",
    "press_thresholds": {"high","low","high_press_trigger_floor","tight_mark_floor"}
  }
}
```

### `validate`

Flags: `--draft`, `--competition <id>`, `--clubs <n>`.

Runs `CustomClubSchema.validate()` plus `LeagueSetupConstraints.scan("custom_club",
...)` with the custom club file and a stature/finance case. Errors are grouped
by the editor step order: Identity, Colours, Stadium, Stature, Squad, Style,
Manager, Academy, Review (the conversation presents Tactics & Style before Squad).

```json
{
  "ok": true, "draft": "user://...", "competition_id": "PL", "clubs": 20,
  "schema_ok": true,
  "errors": [],
  "steps": [{"index":0,"name":"Identity","errors":[]}, ...],
  "constraints": {"ok":true,"scope":"custom_club","count":0,
                  "breaches":[{"id":"C-SETUP-06","detail":"..."}],
                  "checked":14,"total":14,"deferred":0},
  "club": {"...": "init.summary shape"}
}
```

### `save`

Flags: `--draft`, `--competition <id>`, `--clubs <n>`, `--out <file-or-dir>`,
`--full`.

Validates first. `saves_referencing` lists saved league names already using this
club UUID; when non-empty, `drift_warning` and `warnings` explain that overwriting
will show a drift notice in those saves. Writes atomically via
`CustomClubStore.write()` (to `user://custom_clubs/<uuid>.json`), or with `--out`
writes an export copy without touching the store (if `--out` is a directory or
ends with `/`, the file is `<id>.json` inside it).

```json
{
  "ok": true, "id": "<uuid>", "path": "user://...",
  "saved_to_store": true, "exported": false, "overwrote": false,
  "fingerprint": "<sha256>",
  "saves_referencing": ["Season One"],
  "drift_warning": "Overwriting this club will show a drift notice in saved leagues: Season One",
  "warnings": ["..."],
  "validation": {"ok":true,"errors":[],"steps":[],"constraints":{}},
  "club": {"...": "init.summary shape"},
  "club_full?": {}
}
```

Validation failure returns `ok:false` with `errors`, `steps` and `validation`,
and writes nothing.

### `verify`

Flags: `--id <uuid>` (required), `--competition <id>` (default `PL`),
`--slot <club-id>` (optional; defaults to the first seeded non-stub club in the
competition).

Runs the real load paths in isolated scratch save/cache/club folders (never real
saves), always restores paths and cleans scratch files.

```json
{
  "ok": true, "id": "<uuid>", "club": {"...": "init.summary shape"},
  "errors": [],
  "stages": [
    {"name":"store","ok":true,"errors":[],"details":{"id":"...","path":"...","invalid":0}},
    {"name":"editor","ok":true,"errors":[],"details":{"scratch_copy":true,"rows":[...],"kits":{},"stature":{},"validation_errors":[]}},
    {"name":"seed","ok":true,"errors":[],"details":{"competition_id":"PL","slot_id":"ENG-ARS1","replaced_club":"Arsenal","replaced_players":n}},
    {"name":"season","ok":true,"errors":[],"details":{"club_name","club_row","squad_count","manager_id","academy","finances","clubs_count","entries","search_found","replaced_players","replaced_players_remaining"}},
    {"name":"reload","ok":true,"errors":[],"details":{"reopened":true,"verdict":"clean","mutated":false,"drift":[]}},
    {"name":"constraints","ok":true,"errors":[],"details":{"predicates":{},"breaches":[],"checked":14,"total":14}}
  ],
  "predicates": {"C-SETUP-06":true,"C-SETUP-07":true,"C-SETUP-09":true,"C-SETUP-10":true},
  "constraints": {"scope":"custom_club","ok":true,"count":0,"breaches":[],"checked":14,"total":14,
                  "deferred":0,"required":["C-SETUP-06","C-SETUP-07","C-SETUP-09","C-SETUP-10"]},
  "slot_id": "ENG-ARS1", "competition_id": "PL", "save_slug": "custom-club-cli-verify",
  "scratch_root": "user://custom_club_verify_...",
  "scratch_cleaned": true, "scratch_leftover": []
}
```

The season stage checks the club row (identity, formation source, derived colours,
stadium capacity), senior squad count and names, custom manager seating/contract/
spell and no other manager ties, academy grades, restated finances, `save_meta`
custom club entry and fingerprint, `EntitySearch` hits (and no hit under the
replaced name), and replaced club/player excision. The reload stage closes and
reopens the scratch save through `CustomClubLoadCheck` with zero blocked/drift and
no row changes. `ok` is false (exit 1) if any check or predicate fails.

## Quick examples

```bash
tools/custom_club/club_tool.sh init --draft user://custom_club_drafts/rovers.json \
  --name "Harbour Rovers" --stature modest --nation ENG --seed 42
tools/custom_club/club_tool.sh update --draft user://custom_club_drafts/rovers.json \
  --set identity/abbr=HRV --set stadium/capacity=18000 --style high_press --manager low_block
tools/custom_club/club_tool.sh squad --draft user://custom_club_drafts/rovers.json \
  --regenerate --formation 4-3-3 --seed 777
tools/custom_club/club_tool.sh squad --draft user://custom_club_drafts/rovers.json \
  --add --name "Ada Fox" --number 99 --role ST --age 23 --ovr 78 --potential 86
tools/custom_club/club_tool.sh preview --draft user://custom_club_drafts/rovers.json \
  --competition PL --clubs 20
tools/custom_club/club_tool.sh validate --draft user://custom_club_drafts/rovers.json
tools/custom_club/club_tool.sh save --draft user://custom_club_drafts/rovers.json
tools/custom_club/club_tool.sh verify --id <uuid> --competition PL
```
