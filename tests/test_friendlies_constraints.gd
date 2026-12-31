extends GdToolsTest


const PLANT_PATH := "res://data/friendlies_plants.json"

var opened: Array = []


func before_all() -> void:
	FriendliesConstraints.assert_on_breach = false
	TestFriendliesFixture.open("friendlies_constraints")
	assert_true(TestFriendliesFixture.ready(),
		"the friendlies constraints pristine was not created")


func after_all() -> void:
	FriendliesConstraints.assert_on_breach = false
	TestFriendliesFixture.close(opened)


func _fresh(name: String):
	var season := TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		var raw := str((item as Dictionary).get("id", ""))
		if raw != "" and not out.has(raw):
			out.append(raw)
	return out


func _plants() -> Array:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	if not doc is Dictionary:
		return []
	var out: Array = []
	for spec in (doc as Dictionary).get("plants", []):
		if spec is Dictionary:
			out.append(spec)
	return out


func _apply_sql(spec: Dictionary) -> void:
	for raw in spec.get("sql", []):
		if raw is Dictionary:
			var args: Array = []
			for value in (raw as Dictionary).get("binds", []):
				args.append(value)
			PLDatabase.execute(str((raw as Dictionary).get("sql", "")), args)
		else:
			PLDatabase.execute(str(raw), [])


func _probe(spec: Dictionary) -> void:
	var name := str(spec.get("name", "plant"))
	var season := TestFriendliesFixture.fresh("plant_" + name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	_apply_sql(spec)
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var report := FriendliesConstraints.scan("friendlies")
	var found := _ids(report)
	if bool(spec.get("miss", false)):
		assert_true(bool(report.get("ok", false)),
			"%s tripped the oracle: %s" % [name, JSON.stringify(report.get("breaches"))])
		return
	for raw_id in spec.get("expected", []):
		assert_true(found.has(str(raw_id)),
			"%s did not trip %s: %s" % [name, str(raw_id), JSON.stringify(found)])


func test_the_registry_reads_every_friendlies_predicate() -> void:
	var counts := FriendliesConstraints.registry_counts()
	assert_eq(int(counts["total"]), 13, "the registry should hold thirteen predicates")
	assert_eq(int(counts["checked"]), 13, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(FriendliesConstraints.checked_ids().size(), 13,
		"the oracle checks thirteen predicates")


func test_split_scope_modules_feed_the_facade_on_a_clean_save() -> void:
	_fresh("scopes_split")
	var fixtures := FriendliesScopeQueries.friendly_fixtures()
	assert_gt(fixtures.size(), 0, "scope queries lost the minted friendly fixtures")
	assert_eq(FriendliesFormatScopes.cup_formats().size(), 0,
		"format scopes tripped on a clean mint")
	assert_eq(FriendliesOneoffScopes.pairing().size(), 0,
		"one-off pairing tripped on a clean mint")
	assert_eq(FriendliesOneoffScopes.balance().size(), 0,
		"one-off balance tripped on a clean mint")
	assert_eq(FriendliesCalendarScopes.no_clash().size(), 0,
		"calendar clash tripped on a clean mint")
	assert_eq(FriendliesCalendarScopes.coverage().size(), 0,
		"calendar coverage tripped on a clean mint")
	assert_eq(FriendliesConstraintScopes.collect().size(), 0,
		"the facade collect tripped on a clean mint")


func test_a_minted_multi_nation_save_is_green() -> void:
	var season = _fresh("clean_friendlies")
	assert_not_null(season, "the save did not open")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"a minted season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 13, "the clean scan did not run every predicate")


func test_every_plant_trips_its_predicate_and_the_control_stays_clean() -> void:
	var specs := _plants()
	assert_gt(specs.size(), 0, "the friendlies plant corpus is empty")
	for spec in specs:
		_probe(spec as Dictionary)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in _plants():
		if bool((spec as Dictionary).get("miss", false)):
			controls.append(str((spec as Dictionary).get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")


func test_an_all_midseason_modern_save_stays_green_and_runs_modern_checks() -> void:
	var season = _fresh("midseason_oracle")
	assert_not_null(season, "the save did not open")
	PLDatabase.execute("UPDATE save_meta SET value = ? WHERE key = 'season_alignment';",
		[JSON.stringify({"PL": {"mode": "midseason"}, "LL": {"mode": "midseason"}})])
	PLDatabase.execute(
		"DELETE FROM save_meta WHERE key IN ('friendly_windows', 'friendly_tour_cycle');")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	assert_true(FriendliesCalendarScopes.modern_windows() is Dictionary,
		"a modern all-mid-season save fell back to legacy mode")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-09"),
		"mid-season club friendlies were not reported: %s" % JSON.stringify(_ids(report)))
	FriendliesWindows.clear_friendlies("")
	var earliest := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';").get("d", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('current_date', ?);", [earliest])
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	report = FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the all-mid-season save tripped the oracle: %s"
		% JSON.stringify(report.get("breaches")))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('current_date', '2099-01-01');")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	report = FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-11"),
		"the opening clock check was skipped for an all-mid-season save: %s"
		% JSON.stringify(_ids(report)))


func test_the_oracle_reads_the_stored_tour_cycle() -> void:
	var season = _fresh("stored_tour_cycle")
	assert_not_null(season, "the save did not open")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('friendly_windows', "
		+ "'{\"PL\": {\"start\": \"2026-07-25\", \"end\": \"2026-08-14\", \"mw1\": "
		+ "\"2026-08-15\"}, \"LL\": {\"start\": \"2026-07-25\", \"end\": \"2026-08-14\", "
		+ "\"mw1\": \"2026-08-15\"}}');")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('friendly_tour_cycle', "
		+ "'south_america');")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	assert_true(FriendliesCalendarScopes.modern_windows() is Dictionary,
		"the stored-cycle test did not enter the modern branch")
	assert_eq(FriendliesCalendarScopes.tour_cycle(), "south_america",
		"the oracle ignored the stored tour cycle")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-08"),
		"the stored tour cycle did not drive the tour cup check: %s"
		% JSON.stringify(_ids(report)))
	PLDatabase.execute(
		"UPDATE save_meta SET value = 'moon' WHERE key = 'friendly_tour_cycle';")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	assert_eq(FriendliesCalendarScopes.tour_cycle(), "europe",
		"an unknown stored tour cycle was not ignored")


func test_an_unknown_scope_fails_closed() -> void:
	var report := FriendliesConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_fast_detail_active_leagues_are_not_full_demand() -> void:
	var season = _fresh("fast_detail_demand")
	assert_not_null(season, "the fast-detail probe save did not open")
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id = 'LL';")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var leagues := FriendliesScopeQueries.active_leagues()
	assert_true(leagues.has("PL"), "the full-detail league dropped out of demand")
	assert_false(leagues.has("LL"), "a fast-detail league was counted as full demand")


func test_a_reserved_supercup_date_blocks_a_friendly() -> void:
	var season = _fresh("reserved_clash")
	assert_not_null(season, "the reserved-date probe save did not open")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'CS';")
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id = 'CS';")
	PLDatabase.execute(
		"UPDATE competition SET rules = json_set(rules, '$.rounds[0].date', '2026-08-10') "
		+ "WHERE id = 'CS';")
	PLDatabase.execute(
		"UPDATE league_fixture SET kickoff = '2026-08-10' WHERE id = "
		+ "(SELECT id FROM league_fixture WHERE competition_id = 'FR' ORDER BY id LIMIT 1);")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	assert_true(FriendliesCalendarScopes.reserved_dates().has("2026-08-10"),
		"the reserved supercup date was not detected")
	var breaches := FriendliesCalendarScopes.no_clash()
	var reserved := false
	for raw in breaches:
		var detail := str((raw as Dictionary).get("detail", ""))
		if detail.contains("reserved date 2026-08-10"):
			reserved = true
	assert_true(reserved, "a friendly on a reserved date did not trip C-FRIEND-07: %s"
		% JSON.stringify(breaches))


func test_quality_ignores_busy_better_candidates() -> void:
	var season = _fresh("quality_busy")
	assert_not_null(season, "the busy-candidate probe save did not open")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('friendly_windows', ?);",
		[JSON.stringify({
			"PL": {"start": "2026-07-01", "end": "2026-08-14", "mw1": "2026-08-15"},
			"LL": {"start": "2026-07-01", "end": "2026-08-14", "mw1": "2026-08-15"},
			"CH": {"start": "2026-07-01", "end": "2026-08-14", "mw1": "2026-08-15"}})])
	PLDatabase.execute(
		"UPDATE league_fixture SET away_club_id = 'ENG-BIR1' WHERE competition_id = 'FRH_PL' "
		+ "AND away_club_id = 'ESP-RSO1';")
	PLDatabase.execute(
		"UPDATE league_fixture SET home_club_id = 'ENG-BIR1' WHERE competition_id = 'FRH_PL' "
		+ "AND home_club_id = 'ESP-RSO1';")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var planted := _frh_quality_breaches()
	assert_gt(planted.size(), 0, "the planted lower-tier guest did not trip quality")
	var dates: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT kickoff FROM league_fixture WHERE competition_id = 'FRH_PL' "
			+ "ORDER BY kickoff;"):
		dates.append(str(row["kickoff"]))
	var ll_clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'LL' AND stub = 0 ORDER BY id;"):
		ll_clubs.append(str(row["id"]))
	assert_gt(dates.size(), 0, "the England cup has no dates")
	assert_gt(ll_clubs.size(), 0, "the probe save has no La Liga clubs")
	var index := 0
	for date in dates:
		for club in ll_clubs:
			index += 1
			PLDatabase.execute(
				"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
				+ "home_club_id, away_club_id, status, stage, season_index, venue) "
				+ "VALUES (?, 'PL', ?, ?, '15:00', ?, ?, 'pending', '', 0, '');",
				["qbusy-%d" % index, 950 + index, date, club, club])
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var found := _frh_quality_breaches()
	assert_eq(found.size(), 0,
		"a busy La Liga club was treated as an available better guest: %s" % JSON.stringify(found))


func _frh_quality_breaches() -> Array:
	var out: Array = []
	for item in FriendliesGuestScopes.quality():
		if str((item as Dictionary).get("detail", "")).begins_with("FRH_PL"):
			out.append(item)
	return out


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/friendlies_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str((entry as Dictionary).get("id", "")))
	var problems: Array = []
	for spec in _plants():
		var raw := spec as Dictionary
		for raw_id in raw.get("expected", []):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [
					str(raw.get("name", "")), str(raw_id)])
		if not FriendliesConstraints.SCOPES.has(str(raw.get("scope", ""))):
			problems.append("%s: unknown scope" % str(raw.get("name", "")))
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_the_emirates_and_icc_tables_use_their_scoring() -> void:
	var season = _fresh("cup_tables")
	var emirates := ""
	var icc := ""
	for cid in Friendlies.competition_ids():
		var rules := Friendlies.rules(str(cid))
		if not bool(rules.get("tour", false)):
			continue
		var shape := Friendlies.format(str(cid))
		if shape == Friendlies.FORMAT_EMIRATES:
			emirates = str(cid)
		elif shape == Friendlies.FORMAT_ICC:
			icc = str(cid)
	assert_true(emirates != "" and icc != "", "the tour cups are missing")
	assert_eq(FriendlyCupTable.table(Friendlies.TOUR_AUDI).size(), 0,
		"the knockout cup grew a table")
	assert_eq(FriendlyCupTable.table(emirates).size(), 4, "the Emirates table lost clubs")
	assert_eq(FriendlyCupTable.table(icc).size(), 8, "the ICC table lost clubs")
	var efx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[emirates])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE id = ?;", [str(efx["id"])])
	var e_pts := {}
	for row in FriendlyCupTable.table(emirates):
		e_pts[str(row["club_id"])] = int(row["points"])
	assert_eq(int(e_pts[str(efx["home_club_id"])]), 5,
		"Emirates winner points do not add goals")
	assert_eq(int(e_pts[str(efx["away_club_id"])]), 1,
		"Emirates loser points do not add goals")
	var ifx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;", [icc])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1, "
		+ "pens_home = 4, pens_away = 3 WHERE id = ?;", [str(ifx["id"])])
	var i_pts := {}
	for row in FriendlyCupTable.table(icc):
		i_pts[str(row["club_id"])] = int(row["points"])
	assert_eq(int(i_pts[str(ifx["home_club_id"])]), 2,
		"ICC shootout winner does not get two points")
	assert_eq(int(i_pts[str(ifx["away_club_id"])]), 1,
		"ICC shootout loser does not get one point")


func test_format_and_coverage_breaches_are_reported() -> void:
	var season = _fresh("breach_audi")
	PLDatabase.execute(
		"DELETE FROM cup_tie WHERE competition_id = ? AND round_id = 'SF' AND tie_index = 1;",
		[Friendlies.TOUR_AUDI])
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-05"), "broken Audi semis were not reported")
	season = _fresh("breach_emirates")
	var em_id := str(PLDatabase.row(
		"SELECT id FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[Friendlies.TOUR_EMIRATES])["id"])
	PLDatabase.execute(
		"UPDATE league_fixture SET venue = '', extra_time = 1 WHERE id = ?;", [em_id])
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE id = (SELECT id FROM league_fixture "
		+ "WHERE competition_id = ? AND stage = 'D2' ORDER BY id LIMIT 1);",
		[Friendlies.TOUR_EMIRATES])
	report = FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-05"), "broken Emirates shape was not reported")
	season = _fresh("breach_icc")
	var icc_id := str(PLDatabase.row(
		"SELECT id FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[Friendlies.TOUR_ICC])["id"])
	PLDatabase.execute(
		"UPDATE league_fixture SET venue = '', extra_time = 1, status = 'played', "
		+ "home_goals = 1, away_goals = 1, pens_home = -1, pens_away = -1 WHERE id = ?;",
		[icc_id])
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE id = (SELECT id FROM league_fixture "
		+ "WHERE competition_id = ? ORDER BY id DESC LIMIT 1);", [Friendlies.TOUR_ICC])
	report = FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-05"), "broken ICC shape was not reported")
	season = _fresh("breach_pairing")
	PLDatabase.execute(
		"UPDATE save_competition SET active = 0 WHERE competition_id = 'LL';")
	report = FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-06"), "single-nation cross pairing was not reported")
	season = _fresh("breach_empty")
	var ids := Friendlies.competition_ids()
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id IN ("
		+ ConstraintCommon.marks(ids.size()) + ");", ids)
	report = FriendliesConstraints.scan("friendlies")
	assert_true(_ids(report).has("C-FRIEND-05"), "an empty pre-season left cup checks green")
	season = _fresh("breach_leagues")
	PLDatabase.execute("DELETE FROM save_competition;")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = 'competitions';")
	report = FriendliesConstraints.scan("friendlies")
	assert_eq(int(report.get("checked", 0)), 13, "the fallback active-league scan did not run")
