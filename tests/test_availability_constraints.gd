extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_availability_670")
var CACHE_DIR := TestScratch.dir("cache_availability_670")
const SEED := 6670
const COMP := "PL"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	AvailabilityConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_availability_pristine", "generated", "fixture_days", SEED,
		[COMP], false)
	assert_not_null(built, "the availability pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	AvailabilityConstraints.assert_on_breach = true
	AvailabilityConstraints.audit_enabled = false
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the availability pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name LIMIT 1;",
		[COMP]).get("id", ""))


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _player_ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary).get("player_id", "")))
	return out


func _bench_player(club: String, role: String = "") -> String:
	var sql := "SELECT id FROM player WHERE club_id = ? AND squad = 'bench'"
	var bindings: Array = [club]
	if role != "":
		sql += " AND role = ?"
		bindings.append(role)
	sql += " ORDER BY ord LIMIT 1;"
	return str(PLDatabase.row(sql, bindings).get("id", ""))


func _absence_rows(club: String) -> Array:
	return PLDatabase.rows(
		"SELECT player_id, competition_id, kind, grade, days_left, matches_left "
		+ "FROM league_absence WHERE club_id = ? ORDER BY player_id, competition_id;", [club])


func test_the_clean_registry_reads_five_predicates_with_no_deferral() -> void:
	var counts := AvailabilityConstraints.registry_counts()
	assert_eq(int(counts["total"]), 5, "the registry should hold five predicates")
	assert_eq(int(counts["checked"]), 5, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(AvailabilityConstraints.checked_ids().size(), 5,
		"every tiered predicate needs a check")


func test_every_scope_is_green_on_a_clean_season() -> void:
	var season := _fresh("clean")
	var club := _club()
	for scope in AvailabilityConstraints.SCOPES:
		var report := AvailabilityConstraints.scan(str(scope), club)
		assert_true(bool(report.get("ok", false)),
			"the clean %s scan reported %s" % [str(scope), JSON.stringify(report.get("breaches"))])
		assert_eq(int(report.get("checked", 0)), 5, "the %s scan did not run every predicate"
			% str(scope))


func test_a_suspension_is_scoped_to_its_competition() -> void:
	var season := _fresh("ban_scope")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	assert_true(SeasonAvailability.suspend(player, club, 2, "red", "2026-08-15", "FAC"),
		"the cup ban did not land")
	PLRepository.shared().invalidate()
	assert_true(SeasonAvailability.unavailable(club, "FAC").has(player),
		"the cup ban does not apply in the cup")
	assert_false(SeasonAvailability.unavailable(club, league).has(player),
		"a cup ban emptied the league XI")
	var report := AvailabilityConstraints.scan("ban", club)
	assert_true(bool(report.get("ok", false)),
		"a scoped cup ban reported %s" % JSON.stringify(report.get("breaches")))


func test_an_injury_applies_in_every_competition() -> void:
	var season := _fresh("injury_scope")
	var club := _club()
	var player := _bench_player(club)
	assert_true(player != "", "the squad has no bench player")
	SeasonAvailability.injure(player, club, "2026-08-15", "knock", 7, 1.0)
	PLRepository.shared().invalidate()
	for cid in [SeasonAvailability.league_of(club), "FAC", "UCL"]:
		assert_true(SeasonAvailability.unavailable(club, str(cid)).has(player),
			"an injury did not apply in %s" % str(cid))
	var report := AvailabilityConstraints.scan("injury", club)
	assert_true(bool(report.get("ok", false)),
		"a body-wide injury reported %s" % JSON.stringify(report.get("breaches")))


func test_the_out_list_lists_only_the_rows_that_apply() -> void:
	var season := _fresh("out")
	var club := _club()
	var league := SeasonAvailability.league_of(club)
	var cup_player := _bench_player(club)
	var league_player := _bench_player(club, "ST")
	if league_player == cup_player:
		league_player = _bench_player(club, "CB")
	assert_true(cup_player != "" and league_player != "" and cup_player != league_player,
		"the squad needs two distinct bench players")
	SeasonAvailability.suspend(cup_player, club, 1, "red", "2026-08-15", "FAC")
	SeasonAvailability.suspend(league_player, club, 1, "red", "2026-08-15", league)
	PLRepository.shared().invalidate()
	var league_out := _player_ids(SeasonAvailability.absences(club, league))
	assert_true(league_out.has(league_player), "the league OUT list misses the league ban")
	assert_false(league_out.has(cup_player), "the league OUT list shows a cup ban")
	var cup_out := _player_ids(SeasonAvailability.absences(club, "FAC"))
	assert_true(cup_out.has(cup_player), "the cup OUT list misses the cup ban")
	assert_false(cup_out.has(league_player), "the cup OUT list shows a league ban")
	var report := AvailabilityConstraints.scan("out", club)
	assert_true(bool(report.get("ok", false)),
		"the OUT parity check reported %s" % JSON.stringify(report.get("breaches")))


func test_auto_and_watch_settle_the_same_events_into_the_same_rows() -> void:
	var watch_season := _fresh("parity_watch")
	var engine = MatchEngine.new(SEED, _club(), _other_club())
	engine.tick()
	var hurt = null
	var booked = null
	for p in engine.players:
		if int(p.team) != 0:
			continue
		if hurt == null:
			hurt = p
		elif booked == null:
			booked = p
			break
	assert_true(hurt != null and booked != null, "the engine has no home players")
	hurt.injured = true
	booked.yellow = 2
	var home_club := str(engine.teams[0]["id"])
	var away_club := str(engine.teams[1]["id"])
	var hurt_id := str(hurt.key)
	var booked_id := str(booked.key)
	var date := "2026-08-15"
	LeagueSettle.watch(watch_season.record, engine, [], int(watch_season.rng.seed), date, 1, COMP)
	PLRepository.shared().invalidate()
	var watch_rows := _absence_rows(home_club)
	var auto_season := _fresh("parity_auto")
	var home_xi := [{"id": hurt_id}, {"id": booked_id}]
	var events := [
		{"kind": "injury", "player_id": hurt_id, "club_id": home_club},
		{"kind": "yellow", "player_id": booked_id, "club_id": home_club},
		{"kind": "yellow", "player_id": booked_id, "club_id": home_club},
	]
	LeagueSettle.auto(auto_season.record, "fx-parity", home_club, away_club, home_xi, [], events,
		int(auto_season.rng.seed), date, 1, COMP)
	PLRepository.shared().invalidate()
	var auto_rows := _absence_rows(home_club)
	assert_eq(auto_rows, watch_rows, "AUTO and WATCH settled the same events differently")
	var kinds := {}
	for row in auto_rows:
		kinds[str(row.get("player_id", ""))] = str(row.get("kind", ""))
	assert_eq(str(kinds.get(hurt_id, "")), "injury", "the parity probe did not settle the knock")
	assert_eq(str(kinds.get(booked_id, "")), "suspension",
		"the parity probe did not settle the second yellow")


func _other_club() -> String:
	var first := _club()
	for id in TeamData.team_ids(COMP):
		if str(id) != first:
			return str(id)
	return ""


func test_the_boundary_keeps_bans_and_clears_injuries_and_discipline() -> void:
	var season := _fresh("boundary")
	var club := _club()
	var banned := _bench_player(club)
	var hurt := _bench_player(club, "ST")
	if hurt == banned:
		hurt = _bench_player(club, "CB")
	assert_true(banned != "" and hurt != "" and banned != hurt,
		"the squad needs two distinct bench players")
	SeasonAvailability.suspend(banned, club, 2, "red", "2026-08-15", COMP)
	SeasonAvailability.injure(hurt, club, "2026-08-15", "knock", 7, 1.0)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, ?, ?, 5, 0);", [banned, COMP, club])
	assert_true(SeasonArchive.clear_live(season), "the boundary did not run")
	PLRepository.shared().invalidate()
	var report := AvailabilityConstraints.scan("boundary")
	assert_true(bool(report.get("ok", false)),
		"the boundary reported %s" % JSON.stringify(report.get("breaches")))
	var kinds := {}
	var left := {}
	for row in _absence_rows(club):
		kinds[str(row.get("player_id", ""))] = str(row.get("kind", ""))
		left[str(row.get("player_id", ""))] = int(row.get("matches_left", 0))
	assert_eq(str(kinds.get(banned, "")), "suspension", "the suspension did not survive")
	assert_eq(int(left.get(banned, 0)), 2, "the suspension lost its matches")
	assert_false(kinds.has(hurt), "the injury survived the boundary")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_discipline;").get("n", 0)), 0,
		"the discipline tally survived the boundary")


func _probe(name: String) -> void:
	var spec := AvailabilityPlants.plant(name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	var club := _club()
	var overrides := AvailabilityPlants.overrides(spec)
	if bool(overrides.get("boundary", false)):
		SeasonArchive.clear_live(season)
		PLRepository.shared().invalidate()
	var scope := AvailabilityPlants.scope(spec)
	var expected := AvailabilityPlants.expected(spec)
	var pre := _ids(AvailabilityConstraints.scan(scope, club))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	AvailabilityPlants.apply_sql(spec, club)
	PLRepository.shared().invalidate()
	var after := _ids(AvailabilityConstraints.scan(scope, club))
	for raw_id in expected:
		if AvailabilityPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["ban_unknown_competition", "injury_scoped", "out_unknown_kind",
			"settle_zero_ban", "boundary_injury_survives"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in AvailabilityPlants.all():
		if AvailabilityPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/availability_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in AvailabilityPlants.all():
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		var expected: Array = spec.get("expected", [])
		if expected.is_empty():
			problems.append("%s: no expected id" % name)
		for raw_id in expected:
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
			if deferred.has(str(raw_id)):
				problems.append("%s: %s is deferred" % [name, str(raw_id)])
		if not AvailabilityConstraints.SCOPES.has(AvailabilityPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var season := _fresh("bad_scope")
	var report := AvailabilityConstraints.scan("moon", _club())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_an_unknown_club_fails_closed() -> void:
	var report := AvailabilityConstraints.scan("ban", "NOPE")
	assert_false(bool(report.get("ok", true)), "an unknown club passed")
	assert_eq(str(report.get("reason", "")), "no_club", "the scan named another reason")


func test_the_audit_hooks_skip_when_idle_and_run_when_enabled() -> void:
	var season := _fresh("audit")
	AvailabilityConstraints.audit_enabled = false
	var idle := AvailabilityConstraints.after_settle()
	assert_true(bool(idle.get("skipped", false)), "the idle settle audit did not skip")
	var idle_boundary := AvailabilityConstraints.after_boundary()
	assert_true(bool(idle_boundary.get("skipped", false)), "the idle boundary audit did not skip")
	AvailabilityConstraints.audit_enabled = true
	var report := AvailabilityConstraints.after_settle()
	assert_true(report.has("ok"), "the enabled settle audit returned no report")
	assert_true(bool(report.get("ok", false)),
		"a clean settle reported %s" % JSON.stringify(report.get("breaches")))
	var boundary := AvailabilityConstraints.after_boundary()
	assert_true(bool(boundary.get("ok", false)),
		"a clean boundary reported %s" % JSON.stringify(boundary.get("breaches")))
	AvailabilityConstraints.audit_enabled = false


func test_scans_without_a_club_walk_the_save() -> void:
	var season := _fresh("all_clubs")
	for scope in ["ban", "injury", "out"]:
		var report := AvailabilityConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the all-clubs %s scan reported %s"
			% [str(scope), JSON.stringify(report.get("breaches"))])


func test_stale_and_orphan_rows_are_reported() -> void:
	var season := _fresh("stale")
	var club := _club()
	SeasonArchive.clear_live(season)
	var player := _bench_player(club)
	var other := _bench_player(club, "ST")
	if other == player:
		other = _bench_player(club, "CB")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, 'ZZ', ?, 'suspension', 'red', 0, 0, '2026-08-15', '', 1.0);", [player, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES (?, '', ?, 'suspension', 'red', 0, 1, '2026-08-15', '', 1.0);", [other, club])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "VALUES ('GHOST', '', ?, 'injury', 'knock', 0, 0, '2026-08-15', '', 1.0);", [club])
	PLRepository.shared().invalidate()
	var boundary := _ids(AvailabilityConstraints.scan("boundary"))
	assert_true(boundary.has(AvailabilityConstraints.ID_BOUNDARY),
		"the stale boundary was not reported")
	var settle := _ids(AvailabilityConstraints.scan("settle"))
	assert_true(settle.has(AvailabilityConstraints.ID_SETTLE),
		"the orphan and stale rows were not reported")
	var injury := _ids(AvailabilityConstraints.scan("injury", club))
	assert_true(injury.has(AvailabilityConstraints.ID_BODY_INJURY),
		"the zero-day injury was not reported")


func test_the_plant_loader_reads_a_string_statement() -> void:
	var season := _fresh("loader")
	var club := _club()
	AvailabilityPlants.apply_sql(
		{"sql": ["UPDATE player SET club_id = club_id WHERE club_id = ?;"]}, club)
	assert_eq(AvailabilityPlants.scope({}), "ban", "the default scope moved")
	assert_eq(AvailabilityPlants.overrides({}), {}, "a missing overrides block is not empty")
	assert_false(AvailabilityPlants.miss({}), "a missing plant is a control")
	assert_eq(AvailabilityPlants.expected({}), [], "a missing plant has expected ids")


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season := _fresh("breach_log")
	AvailabilityConstraints.clear()
	AvailabilityConstraints.scan("ban", _club())
	AvailabilityConstraints._record([{"id": "C-AVAIL-99", "detail": "x"}])
	AvailabilityConstraints._record([{"id": "C-AVAIL-99", "detail": "x"}])
	var once := AvailabilityConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-AVAIL-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(AvailabilityConstraints.CAP + 4):
		AvailabilityConstraints._record([{"id": "C-AVAIL-C%02d" % index, "detail": "x"}])
	assert_lte(AvailabilityConstraints.breaches().size(), AvailabilityConstraints.CAP,
		"the breach log did not cap")
	AvailabilityConstraints.clear()
	assert_eq(AvailabilityConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(AvailabilityConstraints.deferred().size(), 0, "the domain defers nothing")
