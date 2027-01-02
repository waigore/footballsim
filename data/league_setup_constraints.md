# League setup constraints

Season-setup's named invariants. The machine view is
`data/league_setup_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

The New League wizard chooses one **floor** per nation: the lowest league
simulated, which includes every league above it. Region grouping, the floor
map and the create payload are all derived from data, so a mistake there is a
data error, not a drawing error. Setup has no settle or rollover commit, so
these predicates are proved by the registry lint and the unit proofs in the
wizard suites rather than a runtime oracle hook.

A floor means exactly `LeagueTiers.close_up` of that league: the chosen tier
and every tier above it, in published order. Cups follow the nation, never a
single competition, so a nation whose floor is `NOT IN THIS SAVE` runs no cups
even while its old choice is remembered.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-SETUP-01 | Every seeded country appears in exactly one region, and no country is listed twice. | A |
| C-SETUP-02 | In a world save, the create payload carries every shipped league (less any custom-replaced tiers) plus any custom leagues, each with detail either full or fast and no duplicates; the Full leagues equal the upward close-up of the chosen floors (less replaced tiers, plus custom Full leagues), contain at least one league, and precede every Fast league in payload order. A non-world league-only payload still equals the close-up of its chosen floors. | A |
| C-SETUP-03 | A create payload carries at least one competition, a non-world save runs cups only for a nation whose floor is set, a legacy pre-v29 save keeps its legacy scope and Full cup detail, and a v29+ world save activates every shipped domestic cup and supercup (all 46) plus installed custom cups regardless of the Full selection and cup toggles. A custom cup reports detail full always, and a shipped cup reports full if and only if its country has a Full league, the save cups toggle is on and the country is not in cups_off, otherwise fast. | A |
| C-SETUP-04 | The Season Start default equals south_america if and only if active calendar-year Full domestic league tiers (South America, South Korea, Norway, Sweden) strictly outnumber active Full split-year domestic league tiers (rest of Europe including Denmark, Japan, Australia); Fast-only tiers never count; it equals europe on a tie or when split-year tiers are more, and an explicit player override is always honoured and persisted, including in a single-cycle save. | A, B |
| C-SETUP-05 | Every region's continental toggle is live if and only if at least one nation in that region has a floor set, and it adds only that region's continental competitions. A v29+ world save activates all eight shipped continental competitions regardless of the regional toggles and Full selection, and a continental competition reports detail full if and only if its confederation's toggle is live and at least one nation in its region has a Full league, otherwise fast; a legacy pre-v29 save keeps its legacy scope. | A, B |
| C-SETUP-06 | Every valid custom club file has a unique UUID v4 id matching its file name, the custom club format and a supported version (version 2 files carry no finance_overrides key, while version 1 files stay readable with finance_overrides stripped in memory), optional colours.away_kits holding 0 to 3 kit objects with valid hex shirt and shorts and an optional supported pattern (defaulting to solid), 18 to 35 players with at least 2 goalkeepers, every player carrying a non-empty text name of at most 32 characters and an optional full_name (when present, non-empty trimmed text of at most 64 characters; when omitted in legacy version 1 or 2 files it resolves to name in memory without changing the raw file fingerprint), unique shirt numbers 1 to 99, canonical roles, ages 16 to 42, heights 160 to 210 cm and sub-stats 1 to 99. | A, B |
| C-SETUP-07 | Stature default finances sit inside the target competition's revenue formula at the smallest and largest seeded capacity, academy defaults are 1 to 5 and never drop as stature rises, target squad strength stays within 45 to 92 and never drops as stature rises, the stature table carries no hardcoded preview block, and finance overrides are read only from the placement slot, applied last, verbatim, while any club-file overrides are ignored. | A, B |
| C-SETUP-08 | Custom club placement keeps every competition's club count, places each custom club and replaces each slot at most once, only replaces non-stub clubs in the save's detail = 'full' domestic leagues, rejects any detail = 'fast' slot with a plain-English reason (slot <id> is in <league> (Fast Sim); custom clubs can only be placed in Full leagues), and validates optional finance overrides bounds (whole pounds 0 to 1000000000000; reputation 1 to 99). | A, B |
| C-SETUP-09 | After the placement rewrite no player of a replaced club, nor any of their live simulated stat, archive, history or form rows, remains in the save, and each replaced slot is seated and contracted only to its custom manager. | A, B |
| C-SETUP-10 | Every save_meta custom_clubs entry resolves to a readable, schema-valid file with a matching id and supported version before load succeeds; a missing or invalid file blocks the load with an error naming the club, and fingerprint drift only raises a notice without changing the save. | A, B |
| C-SETUP-11 | Every custom competition file has a unique UUID v4 id matching its file name, the custom competition format and a supported version, a known kind, identity, link mode and parent (a bottom shipped tier or an acyclic saved custom league), zero promotion places with no league above and zero relegation, playoff and playout places with no league below, continental places only when it replaces a shipped tier, a participant list matching the league size with each club listed once and only shipped clubs claimed, optional finance overrides only on custom or inline club slots and within bounds (whole pounds 0 to 1000000000000; reputation 1 to 99), and cup rounds that pair every club down to a single final. | A, B |
| C-SETUP-12 | Every created or migrated league save contains none of the real-world snapshot or unbound sandbox tables (season_stat, career_stat, table_row, fixture, sim_player_stat, sim_club_stat) and none of the snapshot provenance metadata keys (snapshot_date, source, ratings_source); in a bound save, market valuation's form multiplier reads only the save's simulated season stats and returns 1.0 when simulated appearances are zero. | A, B |

| C-SETUP-13 | Selected custom competitions install as a valid dynamic pyramid: no custom parent link loops, at most one custom league attaches below any parent and at most one replaces any shipped tier, an attach parent is not replaced in the same save, every active boundary pair involving a custom league clamps promotion and relegation to the same smaller count, each club is claimed by at most one active league (standalone dual membership is allowed) and each saved custom club is used at most once across competitions and placements, and season rollover preserves every active league's club count. | A, B |
| C-SETUP-14 | Every save_meta custom_competitions entry resolves to a readable, schema-valid file with a matching id and supported version before load succeeds; a missing or invalid file blocks the load with an error naming the competition, fingerprint drift only raises a notice without changing the save, and loading never mutates it. | A, B |

| C-SETUP-15 | Single-player custom club generation and lock-preserving randomization: every generated or randomized player passes the per-player rules of C-SETUP-06 (unique non-empty id, unique shirt 1 to 99, canonical role, age 16 to 42, real date of birth synced to age on the reference date, known nationality, height 160 to 210 cm, sub-stats 1 to 99), carries a trimmed non-empty display name of at most 32 characters and a trimmed non-empty full name of at most 64 characters with single spaces only that conform to the effective nationality's masculine and cultural naming profile in data/youth_names.json, and keeps the squad at 18 to 35 players with at least 2 goalkeepers; every locked core field and locked sub-stat is never rolled (a locked Target OVR is hit exactly whenever unlocked sub-stats give feasible headroom, otherwise the closest feasible integer), sub-stats-only mode changes no bio or identity field including the full name, the single Name lock preserves both the display name and the full name, unlocked names come from the effective Nation's pool and avoid squad duplicates across both name and full name (preferring a different pair on an unlocked re-roll when a free candidate exists), unlocked Height follows the effective Role's band, unlocked Shirt is unique, unlocked Role never drops the squad below 2 goalkeepers, the same seed and state reproduce an identical player, derived ovr, face bars and keeper stats always equal FCRatings.card, and lock state never enters a player or club document. | A, B |
| C-SETUP-16 | Every active competition (Full or Fast; domestic league, domestic cup, supercup, continental competition and custom competition) is classified against epoch E as mid-season with offset 0 when start <= E <= end, as mid-season with offset -1 when start > E and start - 1 year <= E <= end - 1 year, and otherwise as opening with the smallest offset >= 0 making start >= E; every date-bearing field in the rules and any imported real fixtures shift by that offset, and no opening competition is dated before E. | A, B |
| C-SETUP-17 | The mid-season kickoff-note helper is pure (zero SQL queries per refresh), names only region tokens whose active Full tiers land mid-season at the chosen start (Fast-only tiers never count) in the order EUROPE, SOUTH AMERICA, AUS, JPN, KOR, NORDICS with the correct season label (YYYY for offset 0, YYYY–YY for offset -1), uses LAND for multiple tokens and LANDS for one, and returns empty when no active Full competition lands mid-season. | A, B |
| C-SETUP-18 | After New League creation, every fixture of a mid-season competition (Full or Fast) with kickoff < save_meta.opening_date is status = 'played' with summary_only = 1 and has zero match_event rows and zero goal_highlight rows; no unplayed fixture in any competition has kickoff < save_meta.opening_date; every league table row equals the results of its played fixtures; every played cup/continental tie with a round date before opening_date is settled and every next round drawn before opening_date has its ties; league_player_stat.goals equals the attributed goals including summary_goals; every player has at most five player_form rows; and results are identical under different frame slice budgets across all Full and Fast leagues. | A, B |
| C-SETUP-19 | Queued pending_detail transitions normalize any target equal to the stored detail to an empty pending value, preserve nation floor close-up on effective Full tiers (Full tiers form a top prefix of each active nation chain), keep at least one 'full' league across the save, lock custom competitions and custom-club leagues (plus every upper close-up tier above a custom-club league) to 'full' with their plain-English lock reasons, and reject invalid queue or cancel requests atomically without changing any pending value. | A, B |
## Checker

```bash
python tools/constraints/domain_league_setup.py --check --print-summary
python tools/constraints/domain_league_setup.py --plants --print-summary
python tools/constraints/domain_league_setup.py --prove --print-summary
python tools/constraints/domain_league_setup.py --oracle scripts/sim/league/league_setup_constraints.gd
```

`--prove` runs the three predicates over the shipped `data/league_regions.json`
and every plant override, so a plant that should be caught must be caught and
the clean seed must stay green. The GDScript oracle carries the same rules for
the editor and the wizard; the wizard suites prove the payload rule.

## For agents

- Registry: `data/league_setup_constraints.json`; mirror: this page.
- Tier A: `LeagueSetupConstraints.scan("league_setup", payload)`; custom club
  files use `scan("custom_club", {"custom_clubs": [{file, doc}]})`.
- Tier B: `tests/test_league_floors.gd` (round-trip every chain), the wizard
  suites, and the seeded file mutations in `tests/test_custom_club_store.gd`.
- `--prove` also patches `data/custom_club_example.json` with each custom club
  plant; every patch must break C-SETUP-06 and the unknown-key control must not.
- C-SETUP-07: `scan("custom_club", {"stature_cases": [...]})`; each case carries its
  placement `overrides` (club-file overrides are ignored); `--prove` checks
  `data/custom_club_statures.json` against the seeded capacity range, academy and
  squad-strength monotonicity and the absence of a `preview` block, and
  `tests/test_custom_club_stature.gd` fuzzes stature, capacity and placement overrides.
- C-SETUP-06/08/11 plants cover version 2 `finance_overrides` refusal, legacy
  version 1 controls, optional `colours.away_kits` schema (non-list, >3,
  non-object, bad hex, bad pattern and valid 0–3 controls), placement override
  bounds and competition slot override bounds.
- C-SETUP-15: `scan("custom_club", {"single_player_gen": [...]})` checks each
  generate/randomize/sub-stats case (validity, lock preservation, coupling,
  card derivation, calibration, determinism, transient locks);
  `tests/test_custom_club_player_gen.gd` fuzzes seeds, roles, stature strength,
  lock masks, keeper floors and constrained locked sub-stats, and `--prove`
  checks the mirrored Python cases in `data/league_setup_plants.json`.
- C-SETUP-19: `scan("detail_switch", {"detail_cases": [...]})`; plants live in
  `data/league_setup_plants.json`, `--prove` mirrors them in Python, and
  `tests/test_detail_switch_constraints.gd` exercises queued round-trips over
  a real save.
- C-SETUP-08..10: `scan("custom_club", {"placement_cases": [...], "excision":
  {...}, "load_cases": [...]})`; `tests/test_custom_club_placement.gd` fuzzes
  placements and load states over a real created save.
- C-SETUP-11: `scan("custom_competition", {"custom_competitions": [{file, doc}],
  "custom_club_ids": {...}})`; `--prove` patches `data/custom_competition_example.json`
  with each `custom_competition` plant (plus any `others` files), and
  `tests/test_custom_competition_schema.gd` fuzzes the example file.
- Tier C: none. An Alloy partition model may be added later with a plant
  carrying `alloy.broken` in the same change.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
- Do not add a second cascade: a floor is `LeagueTiers.close_up`.
