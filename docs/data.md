# Data — multi-competition snapshot

One SQLite database feeds it.

## Files

| Path | Role |
|------|------|
| `data/pl_snapshot.json` | Competitions, clubs, players, tables, fixtures, `db_version` |
| `data/pl_seed.sqlite` | Seed built from the JSON; `res://`, read-only |
| `data/fc_sheet.csv` | Sofifa EA FC 26 sub-stats and card extras |
| `data/fc_ratings.json` | Face/positional weights and synthesis |
| `data/pl_scoring_envelope.json` | PL scoring bands and the frozen 1X2 Poisson baseline |
| `user://cache/pl_seed_v<N>.sqlite` | Per-version working copy; in-sim stats land here |

A `db_version` bump clears cache and stats.

## Competitions

Thirty-nine leagues, seventeen nations: England's five (`PL`, `CH`, `L1`, `L2`, `NL`), Spain's four
(`LL`/`LL2`/`LL3`/`LL4`), Germany's `BL`/`BL2`, Italy's `SA`/`SB`, the
Netherlands' `ER`/`ED`, France's `FL`/`FL2`, Portugal's `LP1`/`LP2`, Belgium's
`JP`/`CPL`, Scotland's `SPL`/`SCH`, Turkey's `TSL`/`TL1`, Greece's `GSL`/`GSL2`
([DR-20261217-03](https://github.com/waigore/footballsim/wiki/dr-20261217-03)), Czechia's `CZ1`/`CZ2`,
Norway's `ELS`/`OBO`, Austria's `ABL`/`AL2`
([DR-20261221-02](https://github.com/waigore/footballsim/wiki/dr-20261221-02)),
Poland's `EKS`/`PL1`
([DR-20261221-01](https://github.com/waigore/footballsim/wiki/dr-20261221-01)),
Brazil's `BSA`/`BSB`, Argentina's `APD`/`APN` (832 clubs).
Wiki: [DR-20261128-16](https://github.com/waigore/footballsim/wiki/dr-20261128-16) /
[DR-20261206-03](https://github.com/waigore/footballsim/wiki/dr-20261206-03).

LP1 pulls from ESPN `por.1`; LP2 ships curated with Benfica B and Porto B
via `reserve_of`. Belgium's `JP`/`CPL` ship curated with four U23
sides via `reserve_of`. Scotland ships from ESPN `sco.1`/`sco.2`. The seed holds the 198 pre-split
`SPL` fixtures; split rounds follow the MD 33 lock. `SCH` plays 36
matchdays.

Thirty-three cups ship in the seed (`FAC`, `EFLC`, `CS`, `CDR`,
`SCE`, `DFBP`, `DFLS`, `CI`, `SCI`, `KNVB`, `JCS`, `CDF`, `TDC`, `TDP`, `TDL`,
`SCO`, `CC`, `BSC`, `SCUP`, `SLC`, `CDB`, `SCB`, `CAR`, `SCA`, `TK`, `TSK`,
`GFC`, `GSC`, `CZC`, `NMC`, `OFC`, `PP`, `SPP`; wiki
[Domestic cups](https://github.com/waigore/footballsim/wiki/domestic-cups)).
Pools need **stubs**.

## Tool

```bash
python tools/seed/seed.py pl-snapshot seed --competition LL --season 2026
python tools/seed/seed.py pl-snapshot fetch --source espn --season 2026 --competition all
python tools/seed/seed.py pl-snapshot remap
python tools/seed/seed.py pl-snapshot systems --competition all --bump-version
python tools/seed/seed.py pl-snapshot cups --bump-version
python tools/seed/seed.py pl-snapshot ratings --bump-version
python tools/seed/seed.py pl-snapshot build
python tools/seed/seed.py pl-snapshot verify
```

- **One source per run.** `seed` builds clubs and squads from ESPN; ratings
  survive a refresh.
- `fetch` rewrites table, fixtures, identity and season figures; `systems` infers
  each manager's shape; `cups` adds the catalogue, stubs and pools.
- `ratings` remaps `data/fc_sheet.csv` and derives every card.
- `build` writes the seed; `verify` checks counts, ids, starters, pools, cards
  and versions.

## Manager systems

Top-flight (`PL`, `LL`, `BL`, `SA`) rows carry `preferred_formation` and
`second_formation`. `systems` reads each completed fixture's ESPN summary
`rosters[].formation` (cached), taking the mode as preferred and a ≥20% runner-up
over ≥5 samples as second, else the league label and `4-2-3-1`.
`FORMATION_OVERRIDES` keeps authored identities. Lower leagues draw a stable
system from the club id.

Refresh is an agent task
([`update-pl-data-snapshot`](../.agents/skills/update-pl-data-snapshot/SKILL.md));
source policy: wiki
[DR-20261123-01](https://github.com/waigore/footballsim/wiki/dr-20261123-01).

## Poisson scoring envelope

`data/pl_scoring_envelope.json` carries the scoring bands and frozen
win/draw/loss mix: the SoT for the Poisson λ. The report audits λ.

```bash
godot --headless --path . --script res://tools/sim/poisson_calibrate.gd
```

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

`PLRepository` reads it. Cards re-derive from `subs`; wiki
[player-attributes](https://github.com/waigore/footballsim/wiki/player-attributes)
is the SoT.
