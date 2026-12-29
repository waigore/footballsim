# Stat cohort constraints

The read-only stat cohort and radar invariants. The machine view is
`data/stat_cohorts_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-STAT-01 | Every radar profile or average call performs zero writes to SQLite, `LeagueSave`, `SeasonArchive` or save files: `PLDatabase.write_stamp` and `db_epoch` are unchanged, no `PLDatabase.execute` runs, and database/save bytes are identical before and after. | A |
| C-STAT-05 | Cache coherence and batch reads: repeated radar reads within one (`db_epoch`, `write_stamp`) return identical results with zero new SQL; changing either invalidates every cached cohort; each cohort read is one bounded batch query. | A |
| C-STAT-06 | Radar profile exactness and bounds: for every player, outfield `FACE` returns 6 values equal to `player.pac..phy` (and `FCRatings.face_stats`); keeper `FACE` returns exactly 5 values equal to `gk_div`, `gk_han`, `gk_kic`, `gk_ref`, `gk_spd`; outfield `GROUPS` returns 6 values equal to the unweighted mean of the matching `AttrDefs.GROUPS` sub-stats; keeper `GROUPS` returns the 5 `GLOVE` sub-stats; every value is in `[0, 99]` and repeated calls are bit-identical. | A, B |
| C-STAT-07 | Average exactness and safety: `squad_average` is the exact arithmetic mean over every senior and academy player with that `club_id`; `league_average` is the exact arithmetic mean over every senior and academy player at clubs with that `competition_id` whose `rules.kind` is `league`; keeper axes average only `role = 'GK'` players; free agents, unknown clubs/competitions and non-league competitions return `{}`; every average is in `[0, 99]`. | A, B |
