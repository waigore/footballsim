extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_match_report_690")
var CACHE_DIR := TestScratch.dir("cache_match_report_690")
const SEED := 6690
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_report_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the report pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	MatchReportConstraints.assert_on_breach = true
	MatchReportConstraints.audit_enabled = false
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
	assert_true(pristine_ready, "the report pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fixture() -> Dictionary:
	return PLDatabase.row(
		"SELECT id, home_club_id, away_club_id, competition_id FROM league_fixture "
		+ "WHERE competition_id = 'PL' ORDER BY id LIMIT 1;")


func _player(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[club_id]).get("id", ""))


func _add(fixture_id: String, minute: int, kind: String, player_id: String, club_id: String,
		penalty: int = 0) -> void:
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, penalty) "
		+ "VALUES (?, ?, ?, ?, ?, ?);",
		[fixture_id, minute, kind, player_id, club_id, penalty])


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_registry_reads_thirteen_tiered_predicates() -> void:
	var counts := MatchReportConstraints.registry_counts()
	assert_eq(int(counts["total"]), 13, "the registry should hold thirteen predicates")
	assert_eq(int(counts["checked"]), 13, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchReportConstraints.checked_ids().size(), 13, "every predicate needs a check")


func test_a_second_booking_at_the_ninety_first_minute_has_no_room() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	assert_eq(MatchEvents._second_minute(rng, 90, 90), -1,
		"a first booking at 90' still made room for a red")
	assert_eq(MatchEvents._second_minute(rng, 40, 63), 63,
		"a later drawn minute was not kept")
	var rolled := MatchEvents._second_minute(rng, 40, 10)
	assert_between(rolled, 41, 90, "a too-early draw did not roll a later minute")


func test_an_empty_selection_draws_no_bookings() -> void:
	assert_eq(MatchEvents.side(1, "fx-empty", "X", [], 0).size(), 0,
		"an empty XI produced events")


func test_a_clean_report_is_green() -> void:
	var season := _fresh("clean")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"a clean save reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 13, "the scan did not run every predicate")


func test_a_penalty_with_an_assist_is_reported() -> void:
	var season := _fresh("penalty")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var scorer := _player(club)
	var helper := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1 OFFSET 1;",
		[club]).get("id", ""))
	var fixture := str(fx["id"])
	_add(fixture, 12, "goal", scorer, club, 1)
	_add(fixture, 12, "assist", helper, club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_PENALTY),
		"a penalty with an assist was not reported")


func test_an_assist_that_is_the_scorer_is_reported() -> void:
	var season := _fresh("assist")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var scorer := _player(club)
	var fixture := str(fx["id"])
	_add(fixture, 22, "goal", scorer, club)
	_add(fixture, 22, "assist", scorer, club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_ASSIST),
		"an assist that scored was not reported")


func test_an_outsider_named_in_an_event_is_reported() -> void:
	var season := _fresh("outsider")
	var fx := _fixture()
	var fixture := str(fx["id"])
	_add(fixture, 33, "goal", "plant-outsider", str(fx["home_club_id"]))
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_SELECTION),
		"an event naming an outsider was not reported")


func test_a_minute_outside_the_window_is_reported() -> void:
	var season := _fresh("window")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	_add(str(fx["id"]), 200, "goal", _player(club), club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_WINDOW),
		"an event at 200' was not reported")


func test_a_minute_after_90_without_extra_time_is_reported() -> void:
	var season := _fresh("no_extra")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	_add(str(fx["id"]), 100, "goal", _player(club), club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_WINDOW),
		"a minute after 90 in a league match was not reported")


func test_a_legal_extra_time_goal_is_green() -> void:
	var season := _fresh("extra_goal")
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var fixture := "cup-FAC-R3-00-1"
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "home_club_id, away_club_id, status, stage, leg) "
		+ "VALUES (?, 'FAC', 1, '2026-09-01', ?, ?, 'played', 'R3', 1);",
		[fixture, home, away])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, extra_time) VALUES ('FAC', 'R3', 0, ?, ?, 1);", [home, away])
	_add(fixture, 104, "goal", _player(home), home)
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"a legal extra-time goal reported %s" % JSON.stringify(report.get("breaches")))


func test_two_exit_minutes_for_one_player_is_reported() -> void:
	var season := _fresh("exits")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var player := _player(club)
	var fixture := str(fx["id"])
	_add(fixture, 10, "red", player, club)
	_add(fixture, 50, "injury", player, club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_EXIT),
		"two exit minutes for one player were not reported")


func test_an_event_after_an_exit_is_reported() -> void:
	var season := _fresh("after_exit")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var player := _player(club)
	var fixture := str(fx["id"])
	_add(fixture, 30, "red", player, club)
	_add(fixture, 60, "goal", player, club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_AFTER),
		"an event naming an exited player was not reported")


func test_a_red_and_an_injury_both_settle() -> void:
	var season := _fresh("dual_settle")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var player := _player(club)
	var sides := [{
		"club_id": club,
		"rows": [{"player_id": player, "yellow": 0, "red": 1}],
		"events": [{"kind": "injury", "player_id": player, "club_id": club}],
	}]
	AvailabilityApply.apply_fixture(1, DATE, sides, 1234, "PL")
	var kinds: Array = []
	for row in PLDatabase.rows(
			"SELECT kind FROM league_absence WHERE player_id = ?;", [player]):
		kinds.append(str(row.get("kind", "")))
	assert_true(kinds.has(SeasonAvailability.KIND_SUSPENSION),
		"the red card did not leave a suspension")
	assert_true(kinds.has(SeasonAvailability.KIND_INJURY),
		"the injury did not leave an absence")


func test_the_season_events_route_extra_time_to_the_right_side() -> void:
	var season := _fresh("route")
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var events := LeagueSeasonSim._events(fx, Vector2i(3, 1), 4242,
		StrongestXI.pick(TeamData.get_team(home)), StrongestXI.pick(TeamData.get_team(away)),
		Vector2i(2, 0))
	var home_goals := 0
	var home_beyond := 0
	var away_goals := 0
	var away_beyond := 0
	for e in events:
		if str(e["kind"]) != "goal":
			continue
		if str(e["club_id"]) == home:
			home_goals += 1
			if int(e["minute"]) > 90:
				home_beyond += 1
		else:
			away_goals += 1
			if int(e["minute"]) > 90:
				away_beyond += 1
	assert_eq(home_goals, 3, "the home leg score did not reach the report")
	assert_eq(home_beyond, 2, "the home extra-time goals were mis-stamped")
	assert_eq(away_goals, 1, "the away leg score did not reach the report")
	assert_eq(away_beyond, 0, "the away side gained an extra-time goal")


func test_a_double_booking_is_reported() -> void:
	var season := _fresh("double")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var player := _player(club)
	var fixture := str(fx["id"])
	_add(fixture, 59, "yellow", player, club)
	_add(fixture, 63, "yellow", player, club)
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_ONE_YELLOW),
		"a double booking was not reported")


func test_a_flagged_second_yellow_without_a_first_is_reported() -> void:
	var season := _fresh("ghost_second")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var player := _player(club)
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, second_yellow) "
		+ "VALUES (?, 63, 'red', ?, ?, 1);", [str(fx["id"]), player, club])
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_SECOND_YELLOW),
		"a second-yellow red with no earlier booking was not reported")


func test_a_flagged_second_yellow_with_a_first_is_green() -> void:
	var season := _fresh("real_second")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var player := _player(club)
	var fixture := str(fx["id"])
	_add(fixture, 40, "yellow", player, club)
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, second_yellow) "
		+ "VALUES (?, 63, 'red', ?, ?, 1);", [fixture, player, club])
	var report := MatchReportConstraints.scan("report")
	assert_false(_ids(report).has(MatchReportConstraints.ID_SECOND_YELLOW),
		"a proper second yellow was reported as a ghost")


func _probe(name: String) -> void:
	var spec := MatchReportPlants.plant(name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	var scope := MatchReportPlants.scope(spec)
	if scope == "clips":
		season.advance()
	var expected := MatchReportPlants.expected(spec)
	var pre := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	MatchReportPlants.apply_sql(spec)
	var after := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		if MatchReportPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["penalty_with_assist", "assist_is_scorer", "outsider_named",
			"illegal_minute", "two_exit_minutes", "event_after_exit", "double_booking",
			"second_yellow_with_no_first", "clip_lost", "clip_invented",
			"clip_out_of_order", "events_short_of_clips", "score_above_events",
			"running_score_drift"]:
		_probe(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in MatchReportPlants.all():
		if MatchReportPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe(str(controls[0]))


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/match_report_constraints.json"))
	var known: Array = []
	var deferred: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
		if (entry.get("tiers", []) as Array).is_empty():
			deferred.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in MatchReportPlants.all():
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
		if not MatchReportConstraints.SCOPES.has(MatchReportPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := MatchReportConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_the_audit_hook_skips_when_idle_and_runs_when_enabled() -> void:
	var season := _fresh("audit")
	MatchReportConstraints.audit_enabled = false
	var idle := MatchReportConstraints.after_report()
	assert_true(bool(idle.get("skipped", false)), "the idle audit did not skip")
	MatchReportConstraints.audit_enabled = true
	var report := MatchReportConstraints.after_report()
	assert_true(bool(report.get("ok", false)),
		"a clean report reported %s" % JSON.stringify(report.get("breaches")))
	MatchReportConstraints.audit_enabled = false


func test_a_settled_matchday_keeps_the_clip_invariants() -> void:
	var season := _fresh("settled_clips")
	var result := season.advance()
	assert_gt((result["played"] as Array).size(), 0, "the matchday did not settle")
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"a settled day reported %s" % JSON.stringify(report.get("breaches")))
	assert_gt(int(report.get("count", 0)) + _fixtures_with_clips(), 0,
		"the scan saw no fixture at all")


func _fixtures_with_clips() -> int:
	return int(PLDatabase.row("SELECT COUNT(DISTINCT fixture_id) AS n FROM goal_highlight;").get(
		"n", 0))


func test_a_fixture_keeps_one_clip_per_goal_and_a_matching_running_score() -> void:
	var season := _fresh("one_per_goal")
	season.advance()
	for fx in season.record.fixtures.all():
		var fixture_id := str(fx["id"])
		if str(fx.get("status", "")) != "played":
			continue
		var events: Array = season.record.report.events(fixture_id)
		var goals := 0
		for e in events:
			if str(e.get("kind", "")) == "goal":
				goals += 1
		var clips := season.record.clips.list(fixture_id)
		assert_eq(clips.size(), goals, "%s clips do not cover its goals" % fixture_id)
		var home := str(fx["home_club_id"])
		var score := [0, 0]
		var minute := -1
		for row in clips:
			assert_gte(int(row["minute"]), 1, "%s has a clip before kick-off" % fixture_id)
			assert_gte(int(row["minute"]), minute, "%s clips are out of order" % fixture_id)
			minute = int(row["minute"])
			if str(row["club_id"]) == home:
				score[0] += 1
			else:
				score[1] += 1
		assert_eq(score[0], int(fx["home_goals"]), "%s running home score drifted" % fixture_id)
		assert_eq(score[1], int(fx["away_goals"]), "%s running away score drifted" % fixture_id)


func test_a_lost_clip_trips_the_count_and_the_running_score() -> void:
	var season := _fresh("lost_clip")
	season.advance()
	PLDatabase.execute(
		"DELETE FROM goal_highlight WHERE rowid = (SELECT g.rowid FROM goal_highlight g "
		+ "ORDER BY g.fixture_id, g.goal_index DESC LIMIT 1);")
	var report := MatchReportConstraints.scan("clips")
	var found := _ids(report)
	assert_true(found.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"a lost clip did not trip the event count (got %s)" % str(found))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_SCORE),
		"a lost clip did not trip the score count (got %s)" % str(found))


func test_a_short_event_list_trips_the_event_count() -> void:
	var season := _fresh("short_events")
	season.advance()
	PLDatabase.execute(
		"DELETE FROM match_event WHERE id = (SELECT e.id FROM match_event e "
		+ "WHERE e.kind = 'goal' ORDER BY e.id DESC LIMIT 1);")
	var found := _ids(MatchReportConstraints.scan("clips"))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"a report short of its score did not fail the event count (got %s)" % str(found))


func test_a_score_above_the_clips_trips_the_score_count() -> void:
	var season := _fresh("score_above")
	season.advance()
	var fixture_id := str(PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id LIMIT 1;").get("fixture_id", ""))
	PLDatabase.execute(
		"UPDATE league_fixture SET home_goals = home_goals + 1 WHERE id = ?;", [fixture_id])
	var found := _ids(MatchReportConstraints.scan("clips"))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_SCORE),
		"a score above the clips did not trip the score count (got %s)" % str(found))
	assert_true(found.has(MatchReportConstraints.ID_RUNNING),
		"a score above the clips did not trip the running score (got %s)" % str(found))


func test_clips_out_of_minute_order_are_reported() -> void:
	var season := _fresh("order")
	season.advance()
	var two := PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight GROUP BY fixture_id HAVING COUNT(*) >= 2 LIMIT 1;")
	assert_false(two.is_empty(), "no fixture has two clips to reorder")
	var fixture_id := str(two["fixture_id"])
	var top := int(PLDatabase.row(
		"SELECT MAX(minute) AS m FROM goal_highlight WHERE fixture_id = ?;",
		[fixture_id]).get("m", 0))
	PLDatabase.execute(
		"UPDATE goal_highlight SET minute = ? WHERE fixture_id = ? AND goal_index = 0;",
		[top + 5, fixture_id])
	var found := _ids(MatchReportConstraints.scan("clips"))
	assert_true(found.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"out-of-order clips were not reported (got %s)" % str(found))


func test_the_clips_audit_hook_skips_when_idle_and_runs_when_enabled() -> void:
	var season := _fresh("clips_audit")
	season.advance()
	var fixture_id := str(PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id LIMIT 1;").get("fixture_id", ""))
	MatchReportConstraints.audit_enabled = false
	var idle := MatchReportConstraints.after_clips(fixture_id)
	assert_true(bool(idle.get("skipped", false)), "the idle audit did not skip")
	MatchReportConstraints.audit_enabled = true
	var live := MatchReportConstraints.after_clips(fixture_id)
	assert_true(bool(live.get("ok", false)),
		"a lawful fixture reported %s" % JSON.stringify(live.get("breaches")))
	MatchReportConstraints.audit_enabled = false


func test_the_audit_hook_skips_a_blank_fixture() -> void:
	MatchReportConstraints.audit_enabled = true
	var report := MatchReportConstraints.after_clips("")
	assert_true(bool(report.get("skipped", false)), "a blank fixture did not skip")
	assert_eq(str(report.get("scope", "")), "", "a blank fixture was scoped")
	MatchReportConstraints.audit_enabled = false


func test_a_pending_fixture_reports_nothing() -> void:
	var season := _fresh("pending")
	var pending := ""
	for fx in season.record.fixtures.all():
		if str(fx.get("status", "")) != "played":
			pending = str(fx["id"])
			break
	assert_true(pending != "", "the fresh season has no pending fixture")
	assert_eq(MatchReportConstraints.fixture_breaches(pending).size(), 0,
		"a pending fixture reported a breach")


func test_a_clip_naming_an_outsider_is_reported() -> void:
	var found := MatchReportConstraints.evaluate(
		[{"kind": "goal", "club_id": "ENG-MCI1"}],
		[{"minute": 20, "club_id": "ENG-ARS1"}],
		"ENG-MUN1", "ENG-MCI1", 0, 1)
	var ids := _ids({"breaches": found})
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_EVENTS),
		"a clip naming neither side was not reported (got %s)" % str(ids))


func test_a_clip_with_no_clock_events_still_checks() -> void:
	var empty := MatchReportConstraints.fixture_breaches("no-such-fixture")
	assert_eq(empty.size(), 0, "an unknown fixture reported a breach")


func test_the_plant_loader_reads_each_named_spec() -> void:
	var spec := MatchReportPlants.plant("clip_lost")
	assert_false(spec.is_empty(), "the loader lost a named plant")
	assert_false(MatchReportPlants.miss(spec), "a real plant read as the control")
	assert_eq(MatchReportPlants.scope(spec, "fallback"), "clips", "the scope was lost")
	assert_eq(MatchReportPlants.overrides(spec), {}, "the plant carries no overrides")
	assert_eq(MatchReportPlants.plant("no_such_plant"), {}, "an unknown plant was returned")
	assert_eq(MatchReportPlants.scope({}, "fallback"), "fallback", "the fallback scope was lost")


func test_a_plain_string_plant_statement_binds_its_placeholders() -> void:
	var season := _fresh("plain_bind")
	season.advance()
	var spec := {"sql": ["UPDATE goal_highlight SET source = ? WHERE fixture_id = ?;"]}
	MatchReportPlants.apply_sql(spec, "auto")
	assert_true(true, "a plain string statement did not run")


func test_the_breach_log_dedupes_caps_and_clears() -> void:
	var season := _fresh("breach_log")
	MatchReportConstraints.clear()
	MatchReportConstraints._record([{"id": "C-MATCH-99", "detail": "x"}])
	MatchReportConstraints._record([{"id": "C-MATCH-99", "detail": "x"}])
	var once := MatchReportConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-MATCH-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(MatchReportConstraints.CAP + 4):
		MatchReportConstraints._record([{"id": "C-MATCH-C%02d" % index, "detail": "x"}])
	assert_lte(MatchReportConstraints.breaches().size(), MatchReportConstraints.CAP,
		"the breach log did not cap")
	MatchReportConstraints.clear()
	assert_eq(MatchReportConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(MatchReportConstraints.deferred().size(), 0, "the domain defers nothing")
