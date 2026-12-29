# Data — multi-competition snapshot

## Files

| Path | Role |
|------|------|
| `data/pl_snapshot.json` | Competitions, clubs, players, tables, fixtures, `db_version` |
| `data/pl_seed.sqlite` | Seed built from the JSON; `res://`, read-only |
| `data/fc_sheet.csv` | Sofifa EA FC 26 sub-stats and card extras |
| `data/fc_ratings.json` | Face/positional weights, synthesis |
| `data/pl_scoring_envelope.json` | PL scoring bands and the frozen 1X2 Poisson baseline |
| `user://cache/pl_seed_v<N>.sqlite` | Per-version working copy with in-sim stats |

`db_version` bump clears cache/stats.

## Competitions

| Set | Count | Source of truth |
|-----|-------|-----------------|
| Leagues | 64 in 28 nations (1384 clubs) | `LeaguePyramidLinks.BUILT_IN`; seed specs in `COMPETITIONS` (`tools/seed/pl_snapshot.py`) |
| Cups + supercups | 46 | `CUPS` (`tools/seed/cup_seed_data.py`); wiki [Domestic cups](https://github.com/waigore/footballsim/wiki/domestic-cups) |

South America: [DR-20261222-05](https://github.com/waigore/footballsim/wiki/dr-20261222-05).
Cup pools use **stubs** ([DR-20261128-16](https://github.com/waigore/footballsim/wiki/dr-20261128-16),
[DR-20261206-03](https://github.com/waigore/footballsim/wiki/dr-20261206-03)).

Reserves link via `reserve_of`.

Australia: closed `ALM` (ESPN `aus.1`, 12 clubs, two NZ clubs) and
32-club `AUC` ([DR-20261222-03](https://github.com/waigore/footballsim/wiki/dr-20261222-03)).

Japan: ESPN `jpn.1` J1 plus curated J2 (20 each, winter break); 64-club `EMPC`,
60-club `LEVC` over 24 J3/prefectural stubs
([DR-20261222-07](https://github.com/waigore/footballsim/wiki/dr-20261222-07)).

South Korea: `KL1` (12, MD 33 split) and closed `KL2` (14, 39 MDs) from
`fc_sheet.csv`; `KORC` over 6 stubs
([DR-20261222-08](https://github.com/waigore/footballsim/wiki/dr-20261222-08)).

Denmark: `DSL`/`DSL2` (12 each, MD 22 6/6 split) plus 58-club `DBP` over 34 stubs
([DR-20261223-01](https://github.com/waigore/footballsim/wiki/dr-20261223-01)).

Sweden: `ASV`/`SUP` (16 each, 30 MDs) from `fc_sheet.csv`; 64-club `SVC` over 32
stubs ([#2364](https://github.com/waigore/footballsim/issues/2364)).

Switzerland: `SSL`/`SCL`, `SC`
([#2555](https://github.com/waigore/footballsim/issues/2555)).

Israel: `IPL`/`IL2`, `ISC`, `ISSC` ([#2564](https://github.com/waigore/footballsim/issues/2564)).

Scotland: `SPL`/`SCH`, curated `SL1`/`SL2` (10 each, 36 MDs); `SCUP` 52, `SLC` 27
([#2422](https://github.com/waigore/footballsim/issues/2422)).

Italy: curated `SC3`/`SD` (3×20, 9×18, U23 filials; live `CI` preliminary pool)
([#2585](https://github.com/waigore/footballsim/issues/2585)).

AFC: `ACLE`/`ACL2` (67 entrants, 53 stubs; `afc_club_order`)
([#2292](https://github.com/waigore/footballsim/issues/2292)).

## Tool

```bash
python tools/seed/seed.py pl-snapshot seed --competition LL --season 2026
python tools/seed/seed.py pl-snapshot fetch --source espn --season 2026 --competition all
python tools/seed/seed.py pl-snapshot remap
python tools/seed/seed.py pl-snapshot systems --competition all --bump-version
python tools/seed/seed.py pl-snapshot cups --bump-version
python tools/seed/seed.py pl-snapshot ratings --bump-version
python tools/seed/seed.py pl-snapshot afc --bump-version
python tools/seed/seed.py pl-snapshot build
python tools/seed/seed.py pl-snapshot verify
```

- **One source per run.** `seed` builds ESPN clubs and squads; ratings survive.
- `fetch` rewrites tables/fixtures/figures; `systems` infers shapes; `cups` adds
  the catalogue, stubs and pools.
- `ratings` maps `data/fc_sheet.csv` and derives every card; `build` writes the
  seed; `verify` checks counts, ids, starters, pools, cards and versions.

## Manager systems

`PL`, `LL`, `BL`, `SA` carry a preferred/second shape; `systems` takes the
completed-fixture mode (≥20% runner-up over ≥5 samples), else the league label and
`4-2-3-1`. `FORMATION_OVERRIDES` keeps shapes; lower leagues use the club id.
Refresh: [`update-pl-data-snapshot`](../.agents/skills/update-pl-data-snapshot/SKILL.md)
([DR-20261123-01](https://github.com/waigore/footballsim/wiki/dr-20261123-01)).

## Poisson scoring envelope

`data/pl_scoring_envelope.json` carries the scoring bands and frozen
win/draw/loss mix: the SoT for the Poisson λ. Report audits λ.

```bash
godot --headless --path . --script res://tools/sim/poisson_calibrate.gd
```

## Schema

The seed ships 19 tables; saves keep identity and rules:

| Kept in saves | Role |
|---------------|------|
| `metadata` (non-snapshot keys) | `db_version`, `schema_version`, `season_label`, `league_name`, `competition_ids`, `referee` |
| `competition`, `club`, `competition_member`, `player` | Identity and starting world |
| `club_zone`, `uefa_access_rank`, `conmebol_club_ranking`, `afc_club_order`, `uefa_club_prior`, `uefa_association_prior`, `uefa_rank_prior`, `promedio_prior` | Classification rules and starting priors |

`LeagueSaveIsolation` drops six tables (`table_row`, `fixture`, `season_stat`,
`career_stat`, `sim_player_stat`, `sim_club_stat`) and three metadata keys
(`snapshot_date`, `source`, `ratings_source`) on create and v26→v27 migration,
then `VACUUM`s. Unbound pages read the seed snapshot; saves show simulated
records. `REAL FIXTURES` reads Season 1 pairs from the seed before writing
the save; seasons 2+ generate. `PLRepository` hides snapshot doors while bound.
Cards derive from `subs`; wiki
[player-attributes](https://github.com/waigore/footballsim/wiki/player-attributes)
is the SoT.
