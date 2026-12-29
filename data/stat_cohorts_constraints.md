# Stat cohort constraints

The read-only relative-stat service invariants. The machine view is
`data/stat_cohorts_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-STAT-01 | Every percentile, reading, distribution or leaderboard call performs zero writes to SQLite, `LeagueSave`, `SeasonArchive` or save files: `PLDatabase.write_stamp` and `db_epoch` are unchanged, no `PLDatabase.execute` runs, and the database and save bytes are identical before and after. | A |
| C-STAT-02 | For every cohort and metric, percentile equals `round(100 * (count_worse + 0.5 * count_equal) / N)` with `count_worse` on the metric's worse side (`-1` when `N <= 1`), ties share percentile and rank, `rank = count_better + 1`, ordering is monotonic in the metric direction, and leaderboard tie-break is name then id. | A, B |
| C-STAT-03 | Every metric value equals its underlying simulation accessor: `club_finance` fields, `MarketFinance.annual_wages`, `MarketFFPMeasure.headroom`, `DevelopmentView.grades` / `club_academy`, `LeagueUefaCoefficients` club five-season, five-year and seeding value, `conmebol_club_ranking` / `afc_club_order` order, `LeagueLedger.table` / `table_row` season values, player columns and subs, `MarketValuation.value` / `weekly_wage`, `MarketContracts` active wage, `PlayerForm.average`, and `league_player_stat` / `player_season_archive` / `season_stat` / `career_stat`. | A |
| C-STAT-04 | Cohort membership respects scope and eligibility: active domestic leagues in a save (league-kind competitions in the snapshot), same ISO3 for Country, same `LeagueRegions` region for Continent, all eligible for World; players inherit their club cohort plus the optional `MarketValuation.FAMILY` position group; free agents are World-only; missing values are excluded; a cohort of fewer than two values has no percentile. | A, B |
| C-STAT-05 | Cache coherence and batch reads: repeated reads within one `(db_epoch, write_stamp)` return identical results with zero new SQL; changing either invalidates every cached cohort; each distribution is a bounded set of batch queries (no query per entity); World player cohorts are only built on request. | A |
