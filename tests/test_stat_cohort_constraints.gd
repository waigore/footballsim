extends GdToolsTest

const PLANT_PATH := "res://data/stat_cohorts_plants.json"
const REGISTRY_PATH := "res://data/stat_cohorts_constraints.json"
const SEED := 291055
const PRISTINE := "_stat_constraints_pristine"
const PRISTINE_SNAP := "_pristine.sqlite"

var save_dir := TestScratch.dir("saves_stat_cohort_constraints")
var cache_dir := TestScratch.dir("cache_stat_cohort_constraints")
var opened: Array = []
var plants_loaded := false
var plants: Array = []
var pristine_ready := false


func before_all() -> void:
	StatCohortConstraints.assert_on_breach = false
	StatCohortIndex.shared().invalidate()
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestSeasonMint._build_pristine(PRISTINE, SEED, ["PL"], save_dir, true, false,
		false)
	assert_true(built, "the stat constraint pristine season was not created")
	pristine_ready = true


func after_all() -> void:
	StatCohortConstraints.assert_on_breach = false
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.close()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatCohortIndex.shared().invalidate()


func _fresh(name: String):
	assert_true(pristine_ready, "the stat constraint pristine was never snapped")
	for season in opened:
		season.close()
	opened.clear()
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	var season := TestSeasonMint.restore(save_dir, name, PRISTINE_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	StatCohortIndex.shared().invalidate()
	return season


func _load_plants() -> void:
	if plants_loaded:
		return
	plants_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	if parsed is Dictionary:
		plants = (parsed as Dictionary).get("plants", [])


func _plant(name: String) -> Dictionary:
	_load_plants()
	for raw in plants:
		if str((raw as Dictionary).get("name", "")) == name:
			return raw
	return {}


func _expected(spec: Dictionary) -> Array:
	var out: Array = []
	for raw in spec.get("expected", []):
		out.append(str(raw))
	return out


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in (report.get("breaches", []) as Array):
		var raw_id := str((item as Dictionary).get("id", ""))
		if not out.has(raw_id):
			out.append(raw_id)
	return out


func _probe(name: String) -> void:
	var spec := _plant(name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	_fresh("probe_" + name)
	var scope := str(spec.get("scope", ""))
	var clean := StatCohortConstraints.scan(scope)
	for raw_id in _expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "clean save already reported %s" % str(raw_id))
	for raw in spec.get("sql", []):
		PLDatabase.execute(str(raw), [])
	var overrides: Variant = spec.get("overrides", {})
	var after := StatCohortConstraints.scan(scope, overrides if overrides is Dictionary else {})
	var miss := bool(spec.get("miss", false))
	for raw_id in _expected(spec):
		if miss:
			assert_false(_ids(after).has(str(raw_id)), "control mistook a catch of %s" % str(raw_id))
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func test_the_registry_reads_seven_predicates_with_no_deferral() -> void:
	var counts := StatCohortConstraints.registry_counts()
	assert_eq(int(counts["total"]), 9, "nine predicates")
	assert_eq(int(counts["checked"]), 9, "all carry a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(StatCohortConstraints.checked_ids().size(), 9, "all are checked")
	assert_eq(StatCohortConstraints.SCOPES.size(), 9, "every predicate has a scope")
	assert_true(StatCohortConstraints.DEFERRED.is_empty(), "the oracle defers nothing")


func test_every_scope_is_green_on_a_clean_save() -> void:
	_fresh("clean_constraints")
	for scope in StatCohortConstraints.SCOPES:
		var report := StatCohortConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 9, "%s ran every predicate" % str(scope))


func test_the_read_plant_trips_the_write_predicate() -> void:
	_probe("read_writes_the_save")


func test_the_percentile_plant_trips_the_math_predicate() -> void:
	_probe("percentile_drifts")


func test_the_value_plant_trips_the_accessor_predicate() -> void:
	_probe("value_disagrees_with_accessor")


func test_the_family_plant_trips_the_membership_predicate() -> void:
	_probe("unknown_position_family")


func test_the_cache_plant_trips_the_coherence_predicate() -> void:
	_probe("cohort_stale_cache")


func test_the_profile_plant_trips_the_profile_predicate() -> void:
	_probe("radar_profile_drift")


func test_the_profile_axes_plant_trips_the_profile_predicate() -> void:
	_probe("radar_profile_axes_drift")


func test_the_average_plant_trips_the_average_predicate() -> void:
	_probe("radar_average_drift")


func test_the_average_count_plant_trips_the_average_predicate() -> void:
	_probe("radar_average_count_drift")


func test_the_clean_sheet_override_plant_trips_the_clean_sheet_predicate() -> void:
	_probe("clean_sheets_credit_drifts")


func test_the_clean_sheet_row_plant_trips_the_clean_sheet_predicate() -> void:
	_probe("clean_sheets_exceed_apps")


func test_the_curated_override_plant_trips_the_curated_predicate() -> void:
	_probe("curated_board_breaks_invariant")


func test_the_corpus_holds_a_must_miss_control() -> void:
	_load_plants()
	var controls: Array = []
	for raw in plants:
		if bool((raw as Dictionary).get("miss", false)):
			controls.append(str((raw as Dictionary).get("name", "")))
	assert_eq(controls.size(), 1, "the corpus needs exactly one must-miss control")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	_load_plants()
	var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	var known: Array = []
	if registry is Dictionary:
		for entry in (registry as Dictionary).get("predicates", []):
			known.append(str((entry as Dictionary).get("id", "")))
	assert_eq(known.size(), 9, "the registry file holds nine predicates")
	var problems: Array = []
	var names: Array = []
	for raw in plants:
		var spec: Dictionary = raw
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in _expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not StatCohortConstraints.SCOPES.has(str(spec.get("scope", ""))):
			problems.append("%s: unknown scope" % name)
		if not (spec.get("expected", []) is Array) or _expected(spec).is_empty():
			problems.append("%s: expected must be a non-empty list" % name)
		if spec.has("miss") and not (spec.get("miss") is bool):
			problems.append("%s: miss must be true or false" % name)
		if spec.has("overrides") and not (spec.get("overrides") is Dictionary):
			problems.append("%s: overrides must be an object" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := StatCohortConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func _has_id(found: Array, id: String) -> bool:
	for raw in found:
		if str((raw as Dictionary).get("id", "")) == id:
			return true
	return false


func _seed_breaches() -> Array:
	var out: Array = []
	for i in range(8):
		out.append(ConstraintDomain.breach(StatCuratedScopes.ID_CURATED, "seed %d" % i))
	return out


func test_the_checks_short_circuit_without_a_database() -> void:
	_fresh("no_database")
	PLDatabase.close()
	var version := PLDatabase.seed_version()
	var target := PLDatabase.cache_directory().path_join(
		"%s%d.sqlite" % [PLDatabase.CACHE_PREFIX, version]
	)
	var backup := PLDatabase.cache_directory().path_join("blocked_seed_backup.sqlite")
	var target_abs := ProjectSettings.globalize_path(target)
	var backup_abs := ProjectSettings.globalize_path(backup)
	assert_eq(DirAccess.rename_absolute(target_abs, backup_abs), OK, "the seed cache did not move")
	assert_eq(DirAccess.make_dir_recursive_absolute(target_abs), OK, "the seed cache block failed")
	expect_push_error("cannot publish the cached seed")
	var clean := StatCleanSheetScopes.clean_sheets({})
	expect_push_error("cannot publish the cached seed")
	var values := StatCohortValueScopes.values({})
	expect_push_error("cannot publish the cached seed")
	var curated := StatCuratedScopes.curated({})
	assert_eq(DirAccess.remove_absolute(target_abs), OK, "the seed cache block did not remove")
	assert_eq(
		DirAccess.rename_absolute(backup_abs, target_abs), OK, "the seed cache did not restore"
	)
	assert_true(clean.is_empty(), "clean sheets without a database reported breaches")
	assert_true(values.is_empty(), "values without a database reported breaches")
	assert_true(curated.is_empty(), "curated without a database reported breaches")


func test_the_checks_short_circuit_when_the_league_has_no_clubs() -> void:
	_fresh("no_league_clubs")
	PLDatabase.execute("DELETE FROM club WHERE id IN (SELECT club_id FROM league_table);", [])
	var values := StatCohortValueScopes.values({})
	var curated := StatCuratedScopes.curated({})
	assert_true(values.is_empty(), "values without league clubs reported breaches")
	assert_true(curated.is_empty(), "curated without league clubs reported breaches")


func test_clean_sheet_checks_cover_missing_schema_and_bad_rows() -> void:
	_fresh("clean_missing_stat")
	PLDatabase.execute("DROP TABLE league_player_stat;", [])
	var no_stat := StatCleanSheetScopes.clean_sheets({})
	assert_true(
		_has_id(no_stat, StatCleanSheetScopes.ID_CLEAN), "a missing player stat table slipped past"
	)
	_fresh("clean_stat_no_column")
	PLDatabase.execute("ALTER TABLE league_player_stat RENAME TO lps_old;", [])
	PLDatabase.execute(
		(
			"CREATE TABLE league_player_stat (player_id TEXT, competition_id TEXT, "
			+ "club_id TEXT, season_index INTEGER, apps INTEGER, goals INTEGER, "
			+ "assists INTEGER, yellow INTEGER, red INTEGER, summary_goals INTEGER);"
		),
		[]
	)
	var stat_col := StatCleanSheetScopes.clean_sheets({})
	assert_true(
		_has_id(stat_col, StatCleanSheetScopes.ID_CLEAN),
		"a missing player stat column slipped past"
	)
	_fresh("clean_missing_archive")
	PLDatabase.execute("DROP TABLE player_season_archive;", [])
	var no_archive := StatCleanSheetScopes.clean_sheets({})
	assert_true(no_archive.is_empty(), "a missing archive table reported breaches")
	_fresh("clean_archive_no_column")
	PLDatabase.execute("ALTER TABLE player_season_archive RENAME TO psa_old;", [])
	PLDatabase.execute(
		(
			"CREATE TABLE player_season_archive (season_index INTEGER, "
			+ "player_id TEXT, player_name TEXT, competition_id TEXT, club_id TEXT, apps INTEGER, "
			+ "goals INTEGER, assists INTEGER, yellow INTEGER, red INTEGER);"
		),
		[]
	)
	var archive_col := StatCleanSheetScopes.clean_sheets({})
	assert_true(
		_has_id(archive_col, StatCleanSheetScopes.ID_CLEAN),
		"a missing archive column or default slipped past"
	)
	_fresh("clean_bad_rows")
	var player := (
		PLDatabase
		. row(
			(
				"SELECT p.id, p.club_id, c.competition_id FROM player p JOIN club c ON c.id = p.club_id "
				+ "WHERE p.role <> 'GK' AND p.pos <> 'GK' ORDER BY p.id LIMIT 1;"
			)
		)
	)
	var pid := str(player.get("id", ""))
	var club := str(player.get("club_id", ""))
	var comp := str(player.get("competition_id", ""))
	assert_true(pid != "" and club != "" and comp != "", "the pristine save has no outfield player")
	PLDatabase.execute(
		(
			"INSERT INTO league_player_stat (player_id, competition_id, club_id, "
			+ "season_index, apps, goals, assists, yellow, red, clean_sheets, summary_goals) "
			+ "VALUES (?, ?, ?, 0, 1, 0, 0, 0, 0, 1, 0);"
		),
		[pid, comp, club]
	)
	PLDatabase.execute(
		(
			"INSERT INTO player_season_archive (season_index, player_id, player_name, "
			+ "competition_id, club_id, apps, goals, assists, yellow, red, clean_sheets) "
			+ "VALUES (0, ?, 'constraint_archive', ?, ?, 1, 0, 0, 0, 0, 5);"
		),
		[pid, comp, club]
	)
	PLDatabase.execute(
		(
			"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, "
			+ "home_club_id, away_club_id, home_goals, away_goals, status, result_kind) "
			+ "VALUES ('constraint_shutout', ?, 1, '2027-01-01', ?, ?, 0, 0, 'played', '');"
		),
		[comp, club, club]
	)
	var bad := StatCleanSheetScopes.clean_sheets({})
	assert_true((bad as Array).size() >= 2, "bad clean sheet rows and fixtures were not reported")


func test_value_checks_cover_played_fixtures_and_stats() -> void:
	_fresh("value_played")
	var index := StatCohortIndex.shared()
	var scope_id := str(
		PLDatabase.row("SELECT competition_id FROM league_table LIMIT 1;").get("competition_id", "")
	)
	var club_rows := PLDatabase.rows("SELECT club_id FROM league_table ORDER BY club_id;")
	var clubs: Array = []
	for raw in club_rows:
		clubs.append(str((raw as Dictionary).get("club_id", "")))
	assert_true(scope_id != "" and clubs.size() >= 4, "the pristine league needs clubs")
	PLDatabase.execute(
		(
			"UPDATE league_table SET played = 10, won = 5, drawn = 2, lost = 3, "
			+ "gf = 12, ga = 8, points = 17;"
		),
		[]
	)
	StatCohortIndex.shared().invalidate()
	var top_rows := index.leaderboard("club.capacity", "league", scope_id)
	var focus := str((top_rows[0] as Dictionary).get("id", ""))
	var other: Array = []
	for cid in clubs:
		if cid != focus and other.size() < 2:
			other.append(cid)
	var fixture_sql := (
		"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, home_goals, away_goals, status, result_kind) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'played', '');"
	)
	PLDatabase.execute(
		fixture_sql, ["constraint_f1", scope_id, 1, "2026-08-01", focus, other[0], 2, 0]
	)
	PLDatabase.execute(
		fixture_sql, ["constraint_f2", scope_id, 2, "2026-08-02", other[1], focus, 1, 1]
	)
	PLDatabase.execute(
		fixture_sql, ["constraint_f3", scope_id, 3, "2026-08-03", focus, other[1], 0, 1]
	)
	PLDatabase.execute(
		fixture_sql, ["constraint_f4", scope_id, 4, "2026-08-04", other[0], other[1], 1, 0]
	)
	var top_players := index.leaderboard("player.overall", "league", scope_id)
	var top_pid := str((top_players[0] as Dictionary).get("id", ""))
	var top_club := str(
		PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [top_pid]).get("club_id", "")
	)
	(
		PLDatabase
		. execute(
			(
				"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, "
				+ "club_id, season_index, apps, goals, assists, yellow, red, clean_sheets, summary_goals) "
				+ "VALUES (?, ?, ?, 0, 2, 1, 1, 0, 0, 0, 0);"
			),
			[top_pid, scope_id, top_club]
		)
	)
	var keeper_pid := str(
		(
			PLDatabase
			. row(
				(
					"SELECT p.id FROM player p JOIN league_table t ON t.club_id = p.club_id "
					+ "WHERE p.role = 'GK' OR p.pos = 'GK' ORDER BY p.id LIMIT 1;"
				)
			)
			. get("id", "")
		)
	)
	var keeper_club := str(
		PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [keeper_pid]).get("club_id", "")
	)
	(
		PLDatabase
		. execute(
			(
				"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, "
				+ "club_id, season_index, apps, goals, assists, yellow, red, clean_sheets, summary_goals) "
				+ "VALUES (?, ?, ?, 0, 3, 0, 0, 0, 0, 1, 0);"
			),
			[keeper_pid, scope_id, keeper_club]
		)
	)
	PLDatabase.execute(
		(
			"INSERT INTO league_table (club_id, competition_id, played, won, drawn, "
			+ "lost, gf, ga, points) VALUES ('ALB-ALBR11', 'UCL', 5, 3, 1, 1, 7, 3, 10);"
		),
		[]
	)
	StatCohortIndex.shared().invalidate()
	var found := StatCohortValueScopes.values({})
	assert_true(found.is_empty(), "consistent value fixtures reported breaches: %s" % str(found))
	var archive_club: Array = []
	StatCohortValueScopes._club_extra_checks(archive_club, index, "ALB-ALBR11")
	assert_true(archive_club.is_empty(), "a non eligible club reported value breaches")
	var bills := StatCohortReads.club_wage_bill()
	var low_club := ""
	var low_bill := 1.0e30
	for cid in clubs:
		var bill := float(bills.get(cid, 0.0))
		if bill < low_bill:
			low_bill = bill
			low_club = cid
	var other_comp := ""
	for row in StatCohortReads.competition_rows():
		if str(row.get("kind", "")) != "league" or str(row.get("id", "")) == scope_id:
			continue
		var count := int(
			(
				PLDatabase
				. row("SELECT COUNT(*) AS n FROM club WHERE competition_id = ?;", [str(row["id"])])
				. get("n", 0)
			)
		)
		if count > 0:
			other_comp = str(row["id"])
			break
	assert_true(low_club != "" and other_comp != "", "a second league competition is required")
	var saved_actives: Array = LeagueSave.current.actives.duplicate()
	LeagueSave.current.actives.append(other_comp)
	var spread: Array = []
	StatCohortValueScopes._club_extra_checks(spread, index, low_club)
	LeagueSave.current.actives = saved_actives
	assert_true(spread.is_empty(), "a low bill club reported value breaches")
	var curated := StatCuratedScopes.curated({})
	assert_true(
		curated.is_empty(), "consistent curated fixtures reported breaches: %s" % str(curated)
	)
	StatCuratedScopes.check_wage_position(_seed_breaches(), scope_id)


func test_value_checks_cover_missing_club_and_save_states() -> void:
	_fresh("value_no_finance")
	PLDatabase.execute("DROP TABLE club_finance;", [])
	var index := StatCohortIndex.shared()
	var club_id := str(
		PLDatabase.row("SELECT club_id FROM league_table ORDER BY club_id LIMIT 1;").get(
			"club_id", ""
		)
	)
	var no_finance: Array = []
	StatCohortValueScopes._club_extra_checks(no_finance, index, club_id)
	assert_true(no_finance.is_empty(), "missing club finance reported breaches")
	var saved := LeagueSave.current
	LeagueSave.current = null
	var no_save: Array = []
	StatCohortValueScopes._club_extra_checks(no_save, index, club_id)
	var player_found: Array = []
	StatCohortValueScopes._player_extra_checks(player_found, index, "missing")
	LeagueSave.current = saved
	assert_true(no_save.is_empty() and player_found.is_empty(), "a missing save reported breaches")


func test_value_checks_cover_season_start_and_baseline_fallbacks() -> void:
	var saved := LeagueSave.current
	LeagueSave.current = null
	var no_save_month := StatCohortValueScopes._season_start_month()
	LeagueSave.current = saved
	assert_eq(no_save_month, "", "season start month without a save was not empty")
	_fresh("value_no_fixture_table")
	PLDatabase.execute("DROP TABLE league_fixture;", [])
	var opening_month := StatCohortValueScopes._season_start_month()
	assert_eq(opening_month, "2026-07", "the opening date fallback named another month")
	_fresh("value_cleared_dates")
	PLDatabase.execute("DROP TABLE league_fixture;", [])
	LeagueSave.current.meta["opening_date"] = ""
	var today_month := StatCohortValueScopes._season_start_month()
	assert_eq(
		today_month,
		str(LeagueSave.current.current_date()).substr(0, 7),
		"the today fallback named another month"
	)
	_fresh("value_empty_fixture_table")
	PLDatabase.execute("DELETE FROM league_fixture;", [])
	var empty_month := StatCohortValueScopes._season_start_month()
	assert_eq(
		empty_month,
		str(LeagueSave.current.meta.get("opening_date", "")).substr(0, 7),
		"an empty fixture table did not fall back to the opening date"
	)
	var missing := StatCohortValueScopes._baseline_ovr("constraint_missing_player")
	assert_eq(missing, 0.0, "a missing development record reported a baseline")


func test_curated_checks_cover_caps_filters_and_empty_readings() -> void:
	_fresh("curated_caps")
	var filled := _seed_breaches()
	StatCuratedScopes.check_wonderkids(filled, "PL")
	StatCuratedScopes.check_streaks(filled, "PL")
	StatCuratedScopes.check_finance(filled, "PL")
	StatCuratedScopes.check_wage_position(filled, "nowhere")
	StatCuratedScopes.check_streaks(filled, "nowhere")
	_fresh("curated_no_finance")
	PLDatabase.execute("DROP TABLE club_finance;", [])
	StatCuratedScopes.check_finance([], "PL")
	_fresh("curated_no_fixtures")
	PLDatabase.execute("DROP TABLE league_fixture;", [])
	StatCuratedScopes.check_streaks([], "PL")
	PLDatabase.execute("DELETE FROM league_table;", [])
	StatCuratedScopes.check_streaks([], "PL")
