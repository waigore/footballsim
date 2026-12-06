# Data — multi-competition snapshot

Clubs and players ship as one SQLite database that the engine, picker and
encyclopedia all read, so a squad change lands everywhere.

## Files

| Path | Role |
|------|------|
| `data/pl_snapshot.json` | Competitions, clubs, players, tables, fixtures, `db_version` |
| `data/pl_seed.sqlite` | Shipped seed built from the JSON; `res://`, read-only |
| `data/fc_sheet.csv` | Sofifa EA FC 26 sub-stats and card extras |
| `data/fc_ratings.json` | Face/positional weights and synthesis |
| `data/pl_scoring_envelope.json` | PL scoring bands and the frozen 1X2 Poisson baseline |
| `user://cache/pl_seed_v<N>.sqlite` | Per-version working copy; in-sim stats land here |

A `db_version` bump replaces the cache and clears in-sim stats.

## Competitions

Nineteen leagues: England's five tiers (`PL`, `CH`, `L1`, `L2`, `NL`), Spain's
four (`LL`/`LL2`/`LL3`/`LL4`), Germany's `BL`/`BL2`, Italy's `SA`/`SB`, the
Netherlands' `ER`/`ED` — 402 European league clubs, with cup stubs on top. Club
ids country-stable (`ENG-MUN1`), player ids UUIDs. Wiki:
[DR-20261128-16](https://github.com/waigore/footballsim/wiki/dr-20261128-16) /
[DR-20261128-33](https://github.com/waigore/footballsim/wiki/dr-20261128-33) /
[DR-20261206-02](https://github.com/waigore/footballsim/wiki/dr-20261206-02).

Eleven cups and supercups ship beside them (`FAC`, `EFLC`, `CS`, `CDR`, `SCE`,
`DFBP`, `DFLS`, `CI`, `SCI`, `KNVB`, `JCS`; wiki
[Domestic cups](https://github.com/waigore/footballsim/wiki/domestic-cups)).
Their pools need 86 **stub** clubs (colours, tier band, synthetic squad); the
Copa del Rey's tier-3/4 stubs are gone now that real `LL2`/`LL3`/`LL4` clubs
fill round 1, leaving only its 20 fifth-tier preliminary stubs.

## Tool

```bash
python tools/pl_snapshot.py seed --competition LL --season 2026
python tools/pl_snapshot.py fetch --source espn --season 2026 --competition all
python tools/pl_snapshot.py remap
python tools/pl_snapshot.py systems --competition all --bump-version
python tools/pl_snapshot.py cups --bump-version
python tools/pl_snapshot.py ratings --bump-version
python tools/pl_snapshot.py build
python tools/pl_snapshot.py verify
```

- **One source per run.** `seed` builds clubs and squads from ESPN; ratings
  survive a refresh.
- `fetch` rewrites table, fixtures, identity and season figures; `systems` infers
  each manager's shape; `cups` adds the catalogue, stubs and pools.
- `ratings` remaps `data/fc_sheet.csv`, synthesizes the rest, derives every card.
- `build` writes the seed; `verify` checks counts, ids, eleven starters per club,
  cup pools, every card, the catalogue and the versions.

## Manager systems

Top-flight (`PL`, `LL`, `BL`, `SA`) rows carry `preferred_formation` and
`second_formation`. `systems` reads each completed fixture's ESPN summary
`rosters[].formation` (cached), takes the mode as preferred and a ≥20% runner-up
over ≥5 samples as second, else the league label and `4-2-3-1`.
`FORMATION_OVERRIDES` keeps the authored identities, each with a reason. Lower
leagues draw a stable system from the club id; a manager never churns.

Refresh is an agent task:
[`update-pl-data-snapshot`](../.agents/skills/update-pl-data-snapshot/SKILL.md);
source policy wiki
[DR-20261123-01](https://github.com/waigore/footballsim/wiki/dr-20261123-01).

## Poisson scoring envelope

`data/pl_scoring_envelope.json` carries the scoring bands and frozen
win/draw/loss mix: the SoT for the Poisson λ.

```bash
godot --headless --path . --script res://tools/poisson_calibrate.gd
```

The report audits λ for fixed pairings, then seasons.

## Schema

| Table | Holds |
|-------|-------|
| `metadata` | `db_version`, `schema_version`, `season_label`, `snapshot_date`, `source`, `ratings_source`, `competition_ids` |
| `competition`, `club` | Rules JSON; club identity, kit, chosen + preferred/second shape, style, `stub`/`tier`/`region`/`reserve_of` |
| `competition_member` | Club/player ↔ competition membership: squads and cup pools |
| `player` | Identity, role, ratings, keeper stats, `subs`, `extras`, `squad`, `ord` |
| `table_row`, `fixture` | The 2026-27 table and every fixture, each with `competition_id` |
| `season_stat`, `career_stat` | Real figures (`-1` = absent) |
| `sim_player_stat`, `sim_club_stat` | The sim's own record, written after full time |

Reads go through `PLRepository`, keyed by stable ids; `TeamData` is the
engine-facing facade, so the sim never talks SQL. Every card re-derives from its
`subs` through `FCRatings`; the wiki
[player-attributes](https://github.com/waigore/footballsim/wiki/player-attributes)
is the SoT. Watched match reads `subs` via locked blends; Poisson keeps faces.
