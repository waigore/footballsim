# club_tool.sh CLI reference

Run from the repo root:

```bash
tools/custom_club/club_tool.sh <verb> [flags...]
```

The launcher picks Godot from `GODOT_BIN`, else `${GODOT_APP:-/Applications/Godot.app}/Contents/MacOS/Godot`, else `godot` on `PATH`. When Godot is missing it prints a plain error to stderr and exits `127` (no JSON). When `.godot/global_script_class_cache.cfg` is missing or older than the newest `.gd` under `scripts/` or `tools/`, it runs a one-time `--headless --import --quit` (failure forwards the tail to stderr and exits `1`).

It runs:

```bash
godot --headless --no-header --path <root> \
  --script res://tools/custom_club/cli.gd -- <verb> [flags...]
```

- **Stdout** is exactly one JSON object. `cli.gd` prints one `CLUB_TOOL_JSON <json>` line; the launcher prints only that payload to stdout and forwards every other stdout line and all stderr to stderr. If Godot produces no result, the launcher prints `{"ok":false,"verb":"<verb or empty>","errors":["Godot produced no result (exit <code>); see stderr"],"warnings":[]}` and exits with Godot’s code (`1` if it was `0`).
- **Flags** accept `--key value` and `--key=value`. Repeated `--set` flags collect in order. Boolean flags take no value.
- **Envelope:** every result has at least `ok` (bool), `verb` (string), `errors` (array of strings), `warnings` (array of strings). Verb-specific keys follow.
- **Exit codes:**

| Code | Meaning |
|------|---------|
| `0` | The verb’s own job succeeded (`ok: true`). |
| `1` | Failed operation: schema/validation errors (`validate`, `save`), a failed `verify` stage or constraint, or a write failure. |
| `2` | Usage error: unknown verb, unknown flag, missing flag value, mutually exclusive flags, invalid enum or JSON argument, invalid `--set` path. |
| `3` | Not found: club id, draft file, competition, slot or player index. |
| `127` | Launcher could not find Godot (stderr only, no JSON). |

All diagnostics and Godot logs go to stderr; stdout is only the result object.

## Common conventions

- `--draft <path>` is required on every verb after `init`. Relative names go under `user://custom_club_drafts/`. A missing draft file exits `3`.
- `--out <path>` writes to the exact path or, when given an existing directory or trailing `/`, to `<id>.json` inside it.
- `summary` (in `init`, `update`, `squad`):

```json
{"id","name","abbr","nation","stature","stature_label","stadium","capacity",
 "formation","squad_size","keepers","average_ovr","squad_seed","valid"}
```

`valid` is `CustomClubSchema.validate(club, id).ok`. `update` exits `0` when the draft was written even if `valid` is false; its `errors` carry the schema errors, and `validate`/`save` are the gates.

## `catalog`

No flags, writes nothing. Game data comes straight from canonical modules under `data`:

```json
{"ok":true,"verb":"catalog","errors":[],"warnings":[],
 "data":{
   "statures":[{"id","label","capacity","strength","academy","revenue_scale"}],
   "formations":[{"id","roles":["GK",...]}],
   "canonical_roles":["GK",...],"default_formation":"4-2-3-1",
   "presets":[{"id","label","formation","style":{...}}],
   "default_preset":"steady_hand",
   "patterns":[...],"mentalities":[...],"levers":[...],"press_triggers":[...],
   "markings":[...],"style_keys":[...],"personality_keys":[...],
   "academy_keys":[...],"finance_keys":[...],"sub_stat_keys":[...],
   "limits":{"min_capacity":400,"max_capacity":120000,"min_players":18,
             "max_players":35,"min_keepers":2,"min_age":16,"max_age":42,
             "min_height":160,"max_height":210,"max_away_kits":3,
             "abbr_pattern":"^[A-Z]{2,4}$","uuid_pattern":"..."},
   "nations":[{"code","name","display"}],"coded_codes":["ENG",...],
   "competitions":[{"id","name","short_name","country","clubs"}],
   "palette_swatches":["#c8102e",...],
   "taken":{"names":[...],"abbrs":[...]}
 }}
```

- `nations` is every `MarketNationalities.rows()` entry in alphabetical order, including the `Stateless` row (`code: ""`, valid only for a player nationality). `coded_codes` are the 169 non-empty codes valid for club and manager nation.
- `taken` lists seed club names and abbreviations so suggestions avoid collisions.
- `sub_stat_keys` are the 34 `FCRatings.sub_stat_keys()` names.

## `list`

No flags. Lists saved clubs in the store (`user://custom_clubs/` by default):

```json
{"ok":true,"verb":"list","errors":[],"warnings":[],
 "clubs":[{"id","name","abbr","nation","stature","squad_size","avg_ovr",
           "fingerprint","path","legacy_finance_overrides"}],
 "invalid":[{"file","path","errors":["..."]}]}
```

## `init`

Flags: `[--name <text>] [--stature <id>] [--nation <CODE>] [--seed <int>] [--id <uuid>] [--edit <uuid> | --clone <uuid>] [--draft <path>] [--force]`.

- Defaults: `--name` = `CustomClubsFlow.unique_name(CustomClubDefaults.NAME, …)`; `--stature` = `established`; `--nation` = `ENG`; `--seed` = `randi() % 100000`; `--id` = new UUID v4. The draft is `CustomClubDefaults.build(name, stature, nation, seed, id)`.
- The draft path defaults to `user://custom_club_drafts/<club uuid>.json` and is printed absolute in `draft`.
- `init` refuses to overwrite an existing draft without `--force` (exit `1`).
- `--edit <uuid>` reads the saved club from the real store (missing → exit `3`) and uses the stored club unchanged as the draft. A version 1 file with legacy finance overrides adds a one-line notice to `warnings`; `save` upgrades it to version 2.
- `--clone <uuid>` copies the saved club with a new club UUID, a new UUID for every player, and `" (copy)"` appended to the name; it writes only the draft. A `--name` flag replaces the cloned name.
- `--edit` and `--clone` together → exit `2`.
- Unknown stature or nation, or an invalid `--id`, exits `1` with a schema-style message.

Output keys beyond the envelope:

```json
{"draft":"/absolute/path/.../custom_club_drafts/<uuid>.json",
 "club_id":"<uuid>","valid":true,"summary":{...}}
```

## `update`

Flags: `--draft <path>` plus any of `[--json '<object>'] [--set <path>=<value>]... [--style-preset <id>] [--manager-preset <id>] [--auto-colours on|off]`.

Applies in this fixed order:

1. `--json` deep merge: objects merge key by key; arrays and scalars replace; `null` deletes the key.
2. Each `--set <path>=<value>` in order. Paths are dotted: `identity.name`, `colours.primary`, `stadium.capacity`, `tactics.formation`, `manager.levers`, `academy.facilities`. When the existing value is an int, float or bool, the text is coerced to that type; otherwise values starting with `{`, `[`, `"` or equal to `true`, `false`, `null` parse as JSON literals and anything else stays a string. An unknown top-level path or unreachable path exits `2`.
3. `--style-preset <id>` (`CustomClubDraft.apply_style`): fills the eight style values and formation; never touches the manager.
4. `--manager-preset <id>` (`CustomClubDraft.apply_manager`): fills mentality, levers, trait, the five personality values, `press_trigger` and `marking` when the preset sets them; never touches the style.
5. `--auto-colours on|off` (`CustomClubDraft.set_auto_colours`): `off` writes explicit dark/light/text; `on` removes them.

Invalid enum ids, invalid `--json`, invalid `--set` paths or values, or no update flags exit `2`.

Output keys beyond the envelope:

```json
{"draft":"/absolute/path/...","valid":true,"summary":{...}}
```

`errors` holds `CustomClubSchema.validate(club, id).errors`; the verb still exits `0` when the draft was written.

## `squad`

Flags: `--draft <path>` plus exactly one of:

- `--regenerate [--seed <int>]` — replaces all players with
  `CustomClubSquad.generate(CustomClubStature.strength(stature), identity.nation, tactics.formation, seed)` and stores `squad_seed`. Without `--seed`, rolls a new whole seed in `0..99999` different from the previous one (same rule as `CustomClubDraft.reroll_seed`).
- `--add --name <text> [--role <role>] [--age <int>] [--number <int>] [--nationality <text>] [--height <int>] [--ovr <int>] [--potential <int>] [--subs '<json>']`
  - `--role` default `CB` (must be in `Formations.CANONICAL_ROLES`, otherwise exit `2`).
  - `--age` default 21 (16–42); `--height` default 182 (160–210); `--number` default lowest free 1–99; `--nationality` default `MarketNationalities.display(identity.nation)`; `--ovr` default `CustomClubStature.strength(stature)`.
  - Sets a new player UUID, `pos = FCRatings.position_for(role)`, `date_of_birth = CustomClubDraft.birth_for(age, "")`.
  - Sub-stats: `--subs` if given, else `FCRatings.synthesize_for(ovr, role, 0)`; then `CustomClubPlayers.derive(player, subs, role)` fills OVR, the six face stats and five keeper stats. The final sub-stat set must contain all 34 keys with values 1–99.
  - `--potential` (1–99) is stored in `extras.potential`.
  - Refuses at `CustomClubPlayers.MAX_PLAYERS` (35) with an error (exit `1`).
- `--edit <index>` accepts the same optional field flags. Order: name, number, nationality, height; `age` → `date_of_birth = CustomClubDraft.birth_for(age, old)`; `role` → `pos = FCRatings.position_for(role)`; sub-stats = `--subs` merged over the existing subs (final set must have all 34 keys 1–99), else `FCRatings.synthesize_for(ovr, role, 0)` if `--ovr` is given, else the existing subs; then `CustomClubPlayers.derive(player, subs, role)`. Unknown index → exit `3`.
- `--remove <index>` — refuses at `CustomClubPlayers.MIN_PLAYERS` (18) with an error (exit `1`); unknown index → exit `3`.

Exactly one mode is required; none or more than one exits `2`. Malformed JSON in `--subs` exits `2`.

Output keys beyond the envelope:

```json
{"draft":"/absolute/path/...","valid":true,"summary":{...},
 "action":"regenerate|add|edit|remove",
 "players":[{"index","id","name","number","role","age","ovr"}],
 "index?":24,"player?":{...},"removed?":{...},"seed?":777}
```

## `preview`

Flags: `--draft <path> [--competition <id>] [--clubs <int>]`.

Requires a schema-valid draft (otherwise `ok:false`, exit `1`). `--competition` defaults to `PL`; unknown competition exits `3`. `--clubs` defaults to the seed count of non-stub clubs in that competition (fallback 20). The envelope capacity range is the seed `MIN(capacity)`/`MAX(capacity)` across all non-stub clubs.

Output keys beyond the envelope:

```json
{
 "target":{"competition_id":"PL","clubs":20,"capacity_range":[lo,hi],"capacity_used":28000},
 "finances":{
   "computed":{"cash","revenue_base","wage_budget","reputation"},
   "envelope":{"cash":[lo,hi], ...},
   "within_envelope":{"cash":true,"revenue_base":true,"wage_budget":true,"reputation":true}
 },
 "colours":{
   "derived":{"color","color_dark","color_light","shorts","gk_color","text_color"},
   "crest_second":"#ffffff",
   "home_clash":false,
   "away_kits":[{"index","shirt","shorts","pattern","clashes_with_home","warning"}]
 },
 "squad":{
   "count":24,"keepers":3,
   "groups":{"GK","DEF","MID","ATT"},
   "formation_groups":{"GK","DEF","MID","ATT"},
   "average_ovr":72,
   "age":{"min":18,"max":33,"average":24.5},
   "growth_bands":{"GROWING","PEAK","DECLINING"},
   "wages":{"budget","weekly_total","weekly_min","weekly_max",
            "top_earner":{"name","weekly"},
            "by_player":[{"id","name","role","ovr","weekly"}]}
 },
 "academy":{
   "grades":{"facilities","coaching","mentoring"},
   "growth_multiplier","decline_multiplier","mentor_multiplier",
   "growth_speed","decline_after_peak","new_youth_potential","mentor_boost",
   "players_with_mentor":{...}
 },
 "manager":{
   "cadence_seconds":420.0,"stubbornness_bar":8.0,
   "pressing":{"press":0.5,"press_trigger":"standard","tier":"standard",
               "anti_swarm_at_deep_zone":false}
 }
}
```

Every number comes from canonical modules: `CustomClubStature.finances`/`envelope`, `CustomClubRewrite.colours`, `Kits.clash`/`Kits.ink`, `CustomClubAwayKits.list`/`clashes_with_home` (with the Step 2 warning text when a kit clashes with home), `CustomClubPlayers.average_ovr`/`keeper_count`, `MarketNeeds.group_of`, `Formations.jobs`, `DevelopmentCurve.band`/`env_up`/`env_down`/`mentor` with `DevelopmentSeed.mean_peak_age`, `MarketWages.allocate`, `AcademyGradeEffects`, `MatchCadence.tactics_gap`, `LineupPick.stubbornness_bar` and `MatchPressBudget`. `pressing.tier` is `low` when `press < 0.35` and trigger is not `high`, `high` when `press > 0.65` or trigger is `high`, else `standard`.

## `validate`

Flags: `--draft <path> [--competition <id>] [--clubs <int>]`.

Runs `CustomClubSchema.validate(club, id)` and groups errors by editor step using `CustomClubDraft.errors_for(index)` for every index 0–8 (`steps` uses `CustomClubDraft.STEPS`; the Review step returns all errors). It then runs `LeagueSetupConstraints.scan("custom_club", ctx)` with:

- `custom_clubs`: `[{"file":"<id>.json","doc":club}]` → `C-SETUP-06`
- `stature_cases`: `[{"club","competition_id","clubs","result","academy"}]` → `C-SETUP-07`

Output keys beyond the envelope:

```json
{"draft":"/absolute/path/...","valid":true,
 "steps":[{"index":0,"name":"Identity","errors":[]}, ... 9 entries],
 "constraints":{"ok","scope":"custom_club","checked","deferred","total",
                "breaches":[{"id","detail"}],"count"}}
```

Every breach is also copied to `errors` as `"<id>: <detail>"`. `valid` and `ok` are true only when the schema is valid and there are no breaches. Exit `0` when valid, `1` otherwise.

## `save`

Flags: `--draft <path> [--dry-run] [--out <path>]`. `--dry-run` and `--out` together exit `2`.

Runs the same validation as `validate` against the default PL target. If invalid or any breach → `ok:false`, exit `1`, nothing written, draft kept.

`warnings` contains, for every save name in `LeagueSaveCatalog.referencing(id)`:

```text
Save "<name>" uses this club; opening it after the club file changes shows the "edited since this save started" notice and keeps its saved copy.
```

Behaviour:

- `--dry-run`: writes nothing; returns `written:false`, `stored:false`, `path: CustomClubStore.path_for(id)`, `id`, `fingerprint`, `warnings`; exit `0` when valid; draft kept.
- `--out <path>`: writes canonical JSON with `CustomClubStore.atomic_write(folder, path, JSON.stringify(CustomClubSchema.canonical(club), "  ", true))`; does not touch the club store; returns `written:true`, `stored:false`, `id`, `path`, `fingerprint`, `warnings`; draft kept.
- Default: `CustomClubStore.write(club)`; on success returns `written:true`, `stored:true`, `id`, `path`, `fingerprint`, `warnings` and deletes the draft; on failure `ok:false`, exit `1`, draft kept.

## `verify`

Flags: `--id <uuid> [--competition <id>] [--slot <id>] [--keep]`.

Verifies a saved club in the real store without touching real saves or the real club file. Missing `--id` exits `2`; missing club exits `3`; invalid saved club exits `1`.

Preflight only reads the real store and snapshots the real store/saves file names and the club bytes. Scratch work lives in `user://custom_club_verify_<pid>/` with `clubs/`, `saves/` and `cache/`; the three static dirs are redirected there and the saved club bytes are copied so the fingerprint is unchanged.

Stages:

- `store`: `CustomClubStore.list()` contains the id; `CustomClubStore.read(id)` succeeds; schema validation passes. Returns `{"ok","errors","fingerprint"}`.
- `editor`: sets `draft.step` 0–8 with `CustomClubDraft.new(club, false)`, calls `CustomClubSteps.rows(draft)` and requires `draft.errors_for(index)` empty; requires `draft.check()["ok"]` true and `CustomClubRewrite.colours(club.colours)` returns all six keys. Returns `{"ok","errors","steps_checked":9}`.
- `season`: uses the seed DB inside the scratch cache (non-stub `clubs` count for the competition, `--slot` or the first non-stub club ordered by id, and the global non-stub capacity range). Creates a scratch save with `LeagueSaveBoot.create("Verify Club", LeagueRules.defaults(), 1, [competition])`, applies `CustomClubRewrite.apply(save, [{"slot_id": slot, "custom_club_id": id}])`, runs `SeasonBootstrap.seed_save(save, placed.plan)`, then checks the club row (name, short, abbr, formation, `formation_source == ManagerData.CUSTOM_SOURCE`, derived colours, away kits), senior player count/names, removed players absent, manager seating and ties, restated finances, `save_meta` custom club entry/fingerprint, and `EntitySearch` hits for the new name (and no hit for the replaced name). Unknown competition or slot exits `3`. Returns `{"ok","errors","club_id","slot_id","competition_id","players","manager_id","search_found"}`.
- `reload`: closes and reopens the scratch save with `LeagueSave.open(path)`, requires no error, runs `CustomClubLoadCheck.run` requiring empty `blocked` and `drift`, `CustomClubLoadCheck.drift_for` empty, and no club/squad row changes. Returns `{"ok","errors","blocked","drift"}`.

Constraints: `LeagueSetupConstraints.scan("custom_club", ctx)` with `custom_clubs` (`C-SETUP-06`), `stature_cases` (`C-SETUP-07`), `excision` (`C-SETUP-09`) and `load_cases` (`C-SETUP-10`); breaches are copied to `errors` as `"<id>: <detail>"`.

Cleanup always restores `CustomClubStore.dir = CustomClubStore.DEFAULT_DIR`, `LeagueSave.dir = LeagueSave.DEFAULT_DIR` and `PLDatabase.cache_dir = PLDatabase.CACHE_DIR`, calls `LeagueSave.close()`, `PLDatabase.reset()` and `PLRepository.shared().invalidate()`, deletes the scratch tree unless `--keep` was passed, and recomputes the real store/saves snapshot to compare with preflight (`untouched`).

Output keys beyond the envelope:

```json
{"stages":{
   "store":{"ok","errors","fingerprint"},
   "editor":{"ok","errors","steps_checked":9},
   "season":{"ok","errors","club_id","slot_id","competition_id","players",
             "manager_id","search_found"},
   "reload":{"ok","errors","blocked","drift"}
 },
 "constraints":{"ok","scope","checked","deferred","total","breaches","count"},
 "scratch":{"path","removed","kept"},
 "untouched":true}
```

`ok` is true only when every stage is ok, there are zero constraint breaches, and `untouched` is true. Exit `0` or `1`.

## Quick examples

```bash
tools/custom_club/club_tool.sh init --draft user://custom_club_drafts/rovers.json \
  --name "Harbour Rovers" --stature modest --nation ENG --seed 42
tools/custom_club/club_tool.sh update --draft user://custom_club_drafts/rovers.json \
  --set identity.abbr=HRV --set stadium.capacity=18000 --style-preset high_press \
  --manager-preset low_block
tools/custom_club/club_tool.sh squad --draft user://custom_club_drafts/rovers.json \
  --regenerate --seed 777
tools/custom_club/club_tool.sh squad --draft user://custom_club_drafts/rovers.json \
  --add --name "Ada Fox" --number 99 --role ST --age 23 --ovr 78 --potential 86
tools/custom_club/club_tool.sh preview --draft user://custom_club_drafts/rovers.json \
  --competition PL --clubs 20
tools/custom_club/club_tool.sh validate --draft user://custom_club_drafts/rovers.json
tools/custom_club/club_tool.sh save --draft user://custom_club_drafts/rovers.json --dry-run
tools/custom_club/club_tool.sh save --draft user://custom_club_drafts/rovers.json
tools/custom_club/club_tool.sh verify --id <uuid> --competition PL
tools/custom_club/club_tool.sh init --edit <uuid> --draft user://custom_club_drafts/edit.json
tools/custom_club/club_tool.sh init --clone <uuid> --draft user://custom_club_drafts/copy.json
```
