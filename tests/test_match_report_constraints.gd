extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_match_report_690")
var CACHE_DIR := TestScratch.dir("cache_match_report_690")
const PLANT_PATH := "res://data/match_report_plants.json"
const SEED := 6690
const DATE := "2026-08-20"
const PLAYED_SNAP := "_report_played.sqlite"
const SEEDS := 60

var opened: Array = []
var pristine_ready := false
var played_ready := false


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
	var settled := TestSeasonMint.restore(SAVE_DIR, "_report_settled")
	assert_not_null(settled, "the report settled season was not restored")
	settled.advance()
	TestSeasonMint.snapshot(settled, SAVE_DIR, PLAYED_SNAP)
	settled.close()
	played_ready = true


func after_all() -> void:
	MatchReportConstraints.assert_on_breach = true
	MatchReportConstraints.audit_enabled = false
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	TestScratch.release(SAVE_DIR)
	TestScratch.release(CACHE_DIR)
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


func _fresh_played(name: String) -> LeagueSeason:
	assert_true(played_ready, "the report settled season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, PLAYED_SNAP, LeagueSeason.active)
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


func test_the_registry_reads_twenty_seven_tiered_predicates() -> void:
	var counts := MatchReportConstraints.registry_counts()
	assert_eq(int(counts["total"]), 28, "the registry should hold twenty-eight predicates")
	assert_eq(int(counts["checked"]), 28, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchReportConstraints.checked_ids().size(), 28, "every predicate needs a check")


func test_the_facade_collects_from_event_and_tie_families() -> void:
	var season := _fresh("facade_families")
	var events := MatchReportEventChecks.collect()
	var ties := MatchReportTieChecks.collect()
	assert_eq(typeof(events), TYPE_ARRAY, "event checks did not return an array")
	assert_eq(typeof(ties), TYPE_ARRAY, "tie checks did not return an array")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"a clean facade scan reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 28, "the facade did not run every predicate")


func test_a_second_booking_at_the_ninety_first_minute_has_no_room() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	assert_eq(MatchEventDraw._second_minute(rng, 90, 90), -1,
		"a first booking at 90' still made room for a red")
	assert_eq(MatchEventDraw._second_minute(rng, 40, 63), 63,
		"a later drawn minute was not kept")
	var rolled := MatchEventDraw._second_minute(rng, 40, 10)
	assert_between(rolled, 41, 90, "a too-early draw did not roll a later minute")


func test_an_empty_selection_draws_no_bookings() -> void:
	assert_eq(MatchEvents.side(1, "fx-empty", "X", [], 0).size(), 0,
		"an empty XI produced events")


func test_a_clean_report_is_green() -> void:
	var season := _fresh("clean")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"a clean save reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 28, "the scan did not run every predicate")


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
		+ "home_club_id, away_club_id, status, home_goals, away_goals, stage, leg) "
		+ "VALUES (?, 'FAC', 1, '2026-09-01', ?, ?, 'played', 1, 0, 'R3', 1);",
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


func test_a_score_with_no_goal_events_is_reported() -> void:
	var season := _fresh("goal_count")
	var fx := _fixture()
	var fixture := str(fx["id"])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE id = ?;", [fixture])
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_GOAL_COUNT),
		"a saved score with no goal events was not reported")


func test_a_score_matching_its_goal_events_is_green() -> void:
	var season := _fresh("goal_count_ok")
	var fx := _fixture()
	var club := str(fx["home_club_id"])
	var fixture := str(fx["id"])
	var scorer := _player(club)
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE id = ?;", [fixture])
	_add(fixture, 20, "goal", scorer, club)
	var report := MatchReportConstraints.scan("report")
	assert_false(_ids(report).has(MatchReportConstraints.ID_GOAL_COUNT),
		"a matching score was reported as a goal-count breach")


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


func test_a_played_tie_writes_match_events_and_player_lines() -> void:
	var season := _fresh("tie_writes")
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var tie := {
		"label": "SEMI-FINAL 1", "home": home, "away": away,
		"legs": [{"leg": 1, "home": home, "away": away, "home_goals": 3, "away_goals": 2}],
	}
	TieReports.write(season, {"playoffs": {"PL": {"rounds": [{"ties": [tie]}]}}})
	var fixture_id := TieReports.fixture_id("PL", "SEMI-FINAL 1", 1)
	var rows := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ? AND kind <> ?;",
		[fixture_id, CupTied.APPEARANCE])
	assert_gt(int(rows.get("n", 0)), 0, "the played tie wrote no match events")
	var goals := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ? AND kind = 'goal';",
		[fixture_id])
	assert_eq(int(goals.get("n", 0)), 5, "the tie's goal events do not number its score")
	var lines := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = 'PL' AND apps > 0;")
	assert_gt(int(lines.get("n", 0)), 0, "the played tie wrote no player lines")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"the played tie broke a report check: %s" % JSON.stringify(report.get("breaches")))


func test_a_played_tie_with_extra_time_stamps_its_goals_after_ninety() -> void:
	var season := _fresh("tie_extra")
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var tie := {
		"label": "FINAL", "home": home, "away": away,
		"legs": [{"leg": 1, "home": home, "away": away, "home_goals": 2, "away_goals": 1,
			"home_extra": 1, "away_extra": 0, "extra_time": true}],
	}
	TieReports.write(season, {"playoffs": {"PL": {"rounds": [{"ties": [tie]}]}}})
	var fixture_id := TieReports.fixture_id("PL", "FINAL", 1)
	var extra := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ? AND kind = 'goal' "
		+ "AND minute > 90;", [fixture_id])
	assert_eq(int(extra.get("n", 0)), 1, "the extra-time goal was not stamped after 90")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"an extra-time tie broke a report check: %s" % JSON.stringify(report.get("breaches")))


func test_a_tie_report_keeps_the_sampled_winner() -> void:
	var season := _fresh("tie_winner")
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var tie := {
		"label": "FINAL", "home": home, "away": away, "winner_club_id": home,
		"legs": [{"leg": 1, "home": home, "away": away, "home_goals": 1, "away_goals": 1,
			"home_extra": 1, "away_extra": 0, "extra_time": true}],
	}
	TieReports.write(season, {"playoffs": {"PL": {"rounds": [{"ties": [tie]}]}}})
	var fixture_id := TieReports.fixture_id("PL", "FINAL", 1)
	var row := PLDatabase.row(
		"SELECT tie_winner FROM league_fixture WHERE id = ?;", [fixture_id])
	assert_eq(str(row.get("tie_winner", "")), home, "the tie winner did not reach the report")
	var report := MatchReportConstraints.scan("report")
	assert_false(_ids(report).has(MatchReportConstraints.ID_TIE_WINNER),
		"a lawful tie winner was reported as outside its clubs")


func test_settling_a_finished_pyramid_writes_lawful_tie_reports() -> void:
	var pair := LeagueSeason.create("report_settle_pair", "generated", "fixture_days", SEED + 5,
		["PL", "CH"])
	assert_not_null(pair, "the two-tier report season was not created")
	opened.append(pair)
	TestSeasonMint.mark_finished(pair)
	var summary := pair.summary()
	assert_false(summary.is_empty(), "the finished pyramid has no podium")
	assert_false((summary.get("playoffs", {}) as Dictionary).is_empty(),
		"the finished pyramid played no bracket")
	var tie_ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE stage = ?;", [TieReports.STAGE]):
		tie_ids.append(str(row["id"]))
	assert_gt(tie_ids.size(), 0, "the settle wrote no tie fixtures")
	for fixture_id in tie_ids:
		var goals := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ? AND kind = 'goal';",
			[fixture_id]).get("n", 0))
		var score := PLDatabase.row(
			"SELECT home_goals, away_goals FROM league_fixture WHERE id = ?;", [fixture_id])
		assert_eq(goals, int(score.get("home_goals", 0)) + int(score.get("away_goals", 0)),
			"the settled tie %s does not write its score's goals" % fixture_id)
	var report := MatchReportConstraints.scan("report")
	for item in report.get("breaches", []):
		for fixture_id in tie_ids:
			assert_false(str(item.get("detail", "")).contains(str(fixture_id)),
				"a settled tie broke a report check: %s" % JSON.stringify(item))


func _probe(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh("probe_" + name)
	var scope := TestPlants.scope(spec, "report")
	var expected := TestPlants.expected(spec)
	var pre := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	TestPlants.apply_sql(spec)
	var after := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		if TestPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["penalty_with_assist", "assist_is_scorer", "outsider_named",
			"illegal_minute", "two_exit_minutes", "event_after_exit", "double_booking",
			"second_yellow_with_no_first", "clip_missing_for_a_goal_event",
			"clips_short_of_the_score", "clips_end_on_the_wrong_score",
			"score_without_goal_events", "tie_without_events", "tie_winner_outside",
			"own_goal_by_the_gaining_side", "own_goal_that_is_a_penalty",
			"own_goal_counted_in_the_defender_tally"]:
		_probe(name)


func test_a_settled_day_keeps_one_clip_per_goal_against_the_score() -> void:
	var season := _fresh("clips_green")
	season.advance()
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"a settled day reported %s" % JSON.stringify(report.get("breaches")))
	for fx in season.record.fixtures.all():
		var fixture_id := str(fx["id"])
		if str(fx.get("status", "")) != "played":
			continue
		var goals := 0
		for e in season.record.report.events(fixture_id):
			if str(e.get("kind", "")) == "goal":
				goals += 1
		assert_eq(season.record.clips.list(fixture_id).size(), goals,
			"%s clips do not cover its goals" % fixture_id)


func test_a_clip_naming_an_outsider_is_reported() -> void:
	var found := MatchReportClips.evaluate(
		[{"kind": "goal", "club_id": "ENG-MCI1"}],
		[{"minute": 20, "club_id": "ENG-ARS1"}],
		"ENG-MUN1", "ENG-MCI1", 0, 1)
	var ids := _ids({"breaches": found})
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_RUNNING),
		"a clip naming neither side was not reported (got %s)" % str(ids))


func test_a_pending_or_unknown_fixture_reports_nothing() -> void:
	var season := _fresh("clips_pending")
	var pending := ""
	for fx in season.record.fixtures.all():
		if str(fx.get("status", "")) != "played":
			pending = str(fx["id"])
			break
	assert_true(pending != "", "the fresh season has no pending fixture")
	assert_eq(MatchReportClips.breaches(pending).size(), 0,
		"a pending fixture reported a breach")
	assert_eq(MatchReportClips.breaches("no-such-fixture").size(), 0,
		"an unknown fixture reported a breach")


func test_the_clip_audit_hook_skips_when_idle_and_runs_when_enabled() -> void:
	var season := _fresh("clips_audit")
	season.advance()
	var fixture_id := str(PLDatabase.row(
		"SELECT fixture_id FROM goal_highlight ORDER BY fixture_id LIMIT 1;").get(
		"fixture_id", ""))
	MatchReportConstraints.audit_enabled = false
	var idle := MatchReportConstraints.after_clips(fixture_id)
	assert_true(bool(idle.get("skipped", false)), "the idle clip audit did not skip")
	var blank := MatchReportConstraints.after_clips("")
	assert_true(bool(blank.get("skipped", false)), "a blank fixture did not skip")
	MatchReportConstraints.audit_enabled = true
	var live := MatchReportConstraints.after_clips(fixture_id)
	assert_true(bool(live.get("ok", false)),
		"a lawful fixture reported %s" % JSON.stringify(live.get("breaches")))
	MatchReportConstraints.audit_enabled = false


func _probe_clip(name: String) -> void:
	var spec := TestPlants.plant(PLANT_PATH, name)
	assert_true(not spec.is_empty(), "the corpus does not hold %s" % name)
	var season := _fresh_played("clip_probe_" + name)
	var scope := TestPlants.scope(spec, "report")
	var expected := TestPlants.expected(spec)
	var pre := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		assert_false(pre.has(str(raw_id)), "the clean save already reported %s" % str(raw_id))
	TestPlants.apply_sql(spec)
	var after := _ids(MatchReportConstraints.scan(scope))
	for raw_id in expected:
		if TestPlants.miss(spec):
			assert_false(after.has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % str(raw_id))
		else:
			assert_true(after.has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(after)])


func test_the_clip_plant_corpus_trips_each_named_predicate() -> void:
	for name in ["clip_lost", "clip_invented", "clip_out_of_order", "events_short_of_clips",
			"score_above_clips", "clip_score_drift"]:
		_probe_clip(name)


func test_the_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(PLANT_PATH):
		if TestPlants.miss(spec):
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
	for spec in TestPlants.all(PLANT_PATH):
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
		if not MatchReportConstraints.SCOPES.has(TestPlants.scope(spec, "report")):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_an_unknown_scope_fails_closed() -> void:
	var report := MatchReportConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func _played(fixture_id: String, home_goals: int, away_goals: int) -> void:
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
		+ "WHERE id = ?;", [home_goals, away_goals, fixture_id])


func _goal(fixture_id: String, minute: int, club_id: String) -> void:
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id) "
		+ "VALUES (?, ?, 'goal', ?, ?);", [fixture_id, minute, _player(club_id), club_id])


func _clip(fixture_id: String, index: int, minute: int, club_id: String,
		home: String, away: String) -> void:
	PLDatabase.execute(
		"INSERT INTO goal_highlight (fixture_id, goal_index, minute, club_id, home_club_id, "
		+ "away_club_id) VALUES (?, ?, ?, ?, ?, ?);",
		[fixture_id, index, minute, club_id, home, away])


func test_a_lawful_own_goal_tag_is_green() -> void:
	var season := _fresh("own_goal_ok")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var defender := _defender(away)
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE id = ?;", [fixture])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, own_goal) "
		+ "VALUES (?, 20, 'goal', ?, ?, 1);", [fixture, defender, home])
	var report := MatchReportConstraints.scan("report")
	assert_false(_ids(report).has(MatchReportConstraints.ID_OWN_GOAL),
		"a lawful own-goal tag was reported as a breach")


func _defender(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role IN ('CB', 'LB', 'RB', 'LCB', 'RCB') "
		+ "ORDER BY id LIMIT 1;", [club_id]).get("id", ""))


func test_an_own_goal_that_is_a_penalty_is_reported() -> void:
	var season := _fresh("own_goal_pen")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, own_goal, "
		+ "penalty) VALUES (?, 20, 'goal', ?, ?, 1, 1);",
		[fixture, _defender(away), home])
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_OWN_GOAL),
		"an own goal that was also a penalty was not reported")


func test_an_own_goal_by_the_gaining_side_is_reported() -> void:
	var season := _fresh("own_goal_side")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, own_goal) "
		+ "VALUES (?, 20, 'goal', ?, ?, 1);", [fixture, _defender(home), home])
	var report := MatchReportConstraints.scan("report")
	assert_true(_ids(report).has(MatchReportConstraints.ID_OWN_GOAL),
		"an own goal tagged to the gaining side was not reported")


func test_a_lawful_own_goal_tag_is_green_and_adds_a_goal() -> void:
	var season := _fresh("own_goal_count")
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var events: Array = []
	events.append_array(MatchEvents.side(11, "og-count", home,
		StrongestXI.pick(TeamData.get_team(home)), 3))
	events.append_array(MatchEvents.side(23, "og-count", away,
		StrongestXI.pick(TeamData.get_team(away)), 2))
	var tagged := MatchEvents.promote_own_goals(events, 5, "og-count", home, away,
		StrongestXI.pick(TeamData.get_team(home)),
		StrongestXI.pick(TeamData.get_team(away)))
	assert_eq(MatchEvents.scored(tagged, home) + MatchEvents.scored(tagged, away), 5,
		"an own-goal tag moved the goal count")


func test_a_settled_fixture_with_matching_clips_is_green() -> void:
	var season := _fresh("clips_match_green")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	_played(fixture, 1, 1)
	_goal(fixture, 20, home)
	_goal(fixture, 70, away)
	_clip(fixture, 0, 20, home, home, away)
	_clip(fixture, 1, 70, away, home, away)
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"a matching fixture reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 28, "the clip scan did not run every predicate")


func test_a_goal_event_with_no_clip_is_reported() -> void:
	var season := _fresh("clips_missing")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	_played(fixture, 1, 0)
	_goal(fixture, 30, home)
	var report := MatchReportConstraints.scan("clips")
	assert_true(_ids(report).has(MatchReportConstraints.ID_CLIP_COUNT),
		"a goal with no clip went unreported")


func test_a_report_short_of_the_saved_score_is_reported() -> void:
	var season := _fresh("clips_short")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	_played(fixture, 2, 1)
	_goal(fixture, 20, home)
	_clip(fixture, 0, 20, home, home, away)
	var report := MatchReportConstraints.scan("clips")
	assert_true(_ids(report).has(MatchReportConstraints.ID_CLIP_SCORE),
		"a report short of the saved score went unreported")


func test_clips_out_of_order_or_ending_off_the_score_are_reported() -> void:
	var season := _fresh("clips_running")
	var fx := _fixture()
	var fixture := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	_played(fixture, 1, 1)
	_goal(fixture, 20, home)
	_goal(fixture, 70, away)
	_clip(fixture, 0, 70, home, home, away)
	_clip(fixture, 1, 20, away, home, away)
	var report := MatchReportConstraints.scan("clips")
	assert_true(_ids(report).has(MatchReportConstraints.ID_CLIP_RUNNING),
		"clips out of minute order went unreported")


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


func test_the_breach_log_lives_under_the_shared_namespaced_key() -> void:
	var season := _fresh("shared_breach")
	ConstraintOracles.clear()
	MatchReportConstraints._record([{"id": "C-MATCH-98", "detail": "x"}])
	var parsed: Variant = JSON.parse_string(str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = ?;",
		[ConstraintBreaches.META_KEY]).get("value", "{}")))
	assert_true(parsed is Dictionary, "the shared breach log is not an object")
	assert_true((parsed as Dictionary).has("match-report:C-MATCH-98"),
		"the breach was not named under match-report:")
	assert_eq(ConstraintOracles.breaches_for("match-report").size(), 1,
		"the seam does not read the match-report breach")
	assert_true(PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		["match_report_constraint_breaches"]).is_empty(),
		"the domain still writes its own breach key")
	ConstraintOracles.clear()



func test_a_watched_own_goal_survives_the_store() -> void:
	var season := _fresh_played("watched_og")
	var fx := _fixture()
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var defender := PLDatabase.row(
		"SELECT id, club_id FROM player WHERE club_id = ? "
		+ "AND role IN ('CB', 'LCB', 'RCB', 'LB', 'RB') ORDER BY id LIMIT 1;", [away])
	var helper := PLDatabase.row(
		"SELECT id, club_id FROM player WHERE club_id = ? "
		+ "AND role IN ('ST', 'LW', 'RW', 'CAM') ORDER BY id LIMIT 1;", [home])
	assert_false(defender.is_empty(), "the conceding side has no defender")
	assert_false(helper.is_empty(), "the benefiting side has no attacker")
	season.record.report.add_events([
		{"fixture_id": fixture_id, "minute": 30, "kind": "goal",
			"player_id": str(defender["id"]), "club_id": home, "detail": "D. Back",
			"own_goal": true, "penalty": false},
		{"fixture_id": fixture_id, "minute": 30, "kind": "assist",
			"player_id": str(helper["id"]), "club_id": home, "detail": "A. Forward"},
	])
	PLDatabase.execute("UPDATE league_fixture SET home_goals = home_goals + 1 WHERE id = ?;",
		[fixture_id])
	var stored := PLDatabase.row(
		"SELECT kind, own_goal, penalty, player_id, club_id FROM match_event "
		+ "WHERE fixture_id = ? AND own_goal = 1;", [fixture_id])
	assert_eq(str(stored.get("kind", "")), "goal", "the stored own goal is not a goal row")
	assert_eq(int(stored.get("own_goal", 0)), 1, "the stored own goal lost its flag")
	assert_eq(int(stored.get("penalty", 0)), 0, "the stored own goal is also a penalty")
	assert_eq(str(stored.get("player_id", "")), str(defender["id"]),
		"the stored own goal names the wrong man")
	assert_eq(str(stored.get("club_id", "")), home, "the stored own goal sits under the wrong club")
	var line := WikiPlayerLog.parts([{"kind": "goal", "own_goal": true}])
	assert_eq(line, "1 OWN GOAL", "the player line counted the own goal as a goal")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", true)),
		"a persisted watched own goal reported %s" % JSON.stringify(report.get("breaches")))

func _xi() -> Array:
	return StrongestXI.pick(TeamData.get_team("ENG-MCI1"))


func test_penalty_goals_carry_no_assist_and_never_share_a_scorer() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		var events := MatchEvents.side(seed, "fuzz-MCI-BUR", "ENG-MCI1", xi, 6)
		for e in events:
			if str(e["kind"]) == "goal" and bool(e.get("penalty", false)):
				assert_false(e.has("assist_id"), "a penalty carried an assist at seed %d" % seed)
			if str(e["kind"]) != "assist":
				continue
			var minute := int(e["minute"])
			var matched := false
			for goal in events:
				if str(goal["kind"]) != "goal" or int(goal["minute"]) != minute:
					continue
				if str(goal.get("assist_id", "")) != str(e["player_id"]):
					continue
				matched = true
				assert_ne(str(e["player_id"]), str(goal["player_id"]),
					"an assist scored its own goal at seed %d" % seed)
			assert_true(matched, "an assist had no goal at seed %d" % seed)


func test_events_name_the_selection_and_sit_in_the_window() -> void:
	var xi := _xi()
	var known := {}
	for p in xi:
		known[str(p["id"])] = true
	for seed in range(1, SEEDS + 1):
		for e in MatchEvents.side(seed, "fuzz-MCI-ARS", "ENG-MCI1", xi, 4):
			assert_true(known.has(str(e["player_id"])), "an event named an outsider at seed %d" % seed)
			assert_between(int(e["minute"]), 1, 90, "an event left the regulation window")


func test_extra_time_goals_are_split_and_stamped_after_90() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		for extra in [1, 2, 3]:
			var events := MatchEvents.side(seed, "fuzz-ET", "ENG-MCI1", xi, 5, extra)
			var goals := 0
			var beyond := 0
			for e in events:
				var minute := int(e["minute"])
				if str(e["kind"]) == "goal":
					goals += 1
					if minute > 90:
						beyond += 1
				elif str(e["kind"]) != "assist":
					assert_lte(minute, 90, "a card or exit landed in extra time at seed %d" % seed)
			assert_eq(goals, 5, "the scoreline did not reach the report at seed %d" % seed)
			assert_eq(beyond, extra, "the extra-time goals were mis-stamped at seed %d" % seed)


func test_a_report_is_seeded_and_repeatable_including_penalties() -> void:
	var xi := _xi()
	for seed in range(1, 31):
		var a := MatchEvents.side(seed, "fuzz-REPLAY", "ENG-MCI1", xi, 4, 1)
		var b := MatchEvents.side(seed, "fuzz-REPLAY", "ENG-MCI1", xi, 4, 1)
		assert_eq(a.size(), b.size(), "one seed produced two reports at seed %d" % seed)
		for i in range(mini(a.size(), b.size())):
			assert_eq(int(a[i]["minute"]), int(b[i]["minute"]), "the minutes drifted")
			assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]), "the players drifted")
			assert_eq(bool(a[i].get("penalty", false)), bool(b[i].get("penalty", false)),
				"a penalty tag drifted")


func test_a_player_has_one_exit_minute_and_leaves_before_later_events() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		for goals in [0, 3, 5]:
			var events := MatchEvents.side(seed, "fuzz-EXIT", "ENG-MCI1", xi, goals, 1)
			var exit_at := {}
			for e in events:
				var kind := str(e["kind"])
				if kind != "injury" and kind != "red":
					continue
				var id := str(e["player_id"])
				assert_eq(int(e["minute"]), int(exit_at.get(id, e["minute"])),
					"one player left at two minutes at seed %d" % seed)
				exit_at[id] = int(e["minute"])
			for e in events:
				var kind := str(e["kind"])
				if kind == "injury" or kind == "red":
					continue
				var id := str(e["player_id"])
				if exit_at.has(id):
					assert_lt(int(e["minute"]), int(exit_at[id]),
						"a %s named an exited player at seed %d" % [kind, seed])


func test_a_red_and_an_injury_on_one_player_both_survive() -> void:
	var rows := [
		{"player_id": "p1", "minute": 17, "kind": "red"},
		{"player_id": "p1", "minute": 72, "kind": "injury"},
	]
	var kept := MatchEvents.collapse_exits(rows)
	assert_eq(kept.size(), 2, "the later exit outcome was dropped")
	var seen := {}
	for row in kept:
		assert_eq(int(row["minute"]), 17, "the exit outcomes do not share the earlier minute")
		seen[str(row["kind"])] = true
	assert_true(seen.has("red") and seen.has("injury"), "an exit outcome went missing")


func test_a_short_or_empty_side_keeps_every_goal_attributable() -> void:
	for size in [0, 1, 3, 5]:
		var xi := _xi().slice(0, size)
		for seed in range(1, 41):
			var events := MatchEvents.side(seed, "short-%d-%d" % [size, seed], "ENG-MCI1", xi, 6)
			var exit_at := {}
			for e in events:
				var kind := str(e["kind"])
				if kind != "red" and kind != "injury":
					continue
				var id := str(e["player_id"])
				if not exit_at.has(id):
					exit_at[id] = int(e["minute"])
			for e in events:
				if str(e["kind"]) != "goal":
					continue
				var id := str(e["player_id"])
				if exit_at.has(id):
					assert_lt(int(e["minute"]), int(exit_at[id]),
						"size %d seed %d stamped a goal after the scorer left" % [size, seed])
			var count := MatchEvents.scored(events, "ENG-MCI1")
			var reduced := MatchEvents.reduce_score(Vector2i(6, 0), events, "ENG-MCI1", "X")
			assert_eq(reduced.x, count,
				"size %d seed %d reduced the score past its goal events" % [size, seed])


func test_a_full_side_never_loses_a_goal_to_the_score_reduction() -> void:
	var xi := _xi()
	for seed in range(1, 61):
		var events := MatchEvents.side(seed, "full-%d" % seed, "ENG-MCI1", xi, 6)
		var reduced := MatchEvents.reduce_score(Vector2i(6, 0), events, "ENG-MCI1", "X")
		assert_eq(reduced.x, 6, "seed %d lost a goal on a full side" % seed)


func test_a_clean_sweep_never_reports_a_second_exit_minute() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		var events := MatchEvents.side(seed, "fuzz-SWEEP", "ENG-MCI1", xi, 3)
		var minutes := {}
		for e in events:
			var kind := str(e["kind"])
			if kind != "injury" and kind != "red":
				continue
			var id := str(e["player_id"])
			if minutes.has(id):
				assert_eq(int(e["minute"]), int(minutes[id]),
					"two exit minutes for one player at seed %d" % seed)
			minutes[id] = int(e["minute"])


func test_the_auto_clips_always_number_the_saved_score() -> void:
	var away := "ENG-BUR1"
	for seed in range(1, 31):
		var home_goals := seed % 5
		var away_goals := (seed * 3) % 4
		var events: Array = []
		events.append_array(MatchEvents.side(seed + 11, "fuzz-CLIP", "ENG-MCI1", _xi(),
			home_goals))
		events.append_array(MatchEvents.side(seed + 23, "fuzz-CLIP", away,
			StrongestXI.pick(TeamData.get_team(away)), away_goals))
		var clips := _build_clips("fuzz-CLIP", events, "ENG-MCI1")
		var goal_events := 0
		for e in events:
			if str(e.get("kind", "")) == "goal":
				goal_events += 1
		assert_eq(clips.size(), goal_events, "seed %d clips do not cover its goals" % seed)
		assert_eq(clips.size(), home_goals + away_goals,
			"seed %d clips do not cover its score" % seed)
		var score := [0, 0]
		var minute := -1
		for row in clips:
			assert_gte(int(row["minute"]), minute, "seed %d clips are out of order" % seed)
			minute = int(row["minute"])
			if str(row["club_id"]) == "ENG-MCI1":
				score[0] += 1
			else:
				score[1] += 1
		assert_eq(score[0], home_goals, "seed %d running home score drifted" % seed)
		assert_eq(score[1], away_goals, "seed %d running away score drifted" % seed)
		var breaches := MatchReportClips.evaluate(events, clips, "ENG-MCI1", away,
			home_goals, away_goals)
		assert_eq(breaches.size(), 0,
			"seed %d reported %s" % [seed, JSON.stringify(breaches)])


func test_a_short_clip_list_is_caught_at_every_seed() -> void:
	var away := "ENG-BUR1"
	for seed in range(1, 21):
		var events: Array = []
		events.append_array(MatchEvents.side(seed + 11, "fuzz-SHORT", "ENG-MCI1", _xi(), 3))
		events.append_array(MatchEvents.side(seed + 23, "fuzz-SHORT", away,
			StrongestXI.pick(TeamData.get_team(away)), 2))
		var clips := _build_clips("fuzz-SHORT", events, "ENG-MCI1")
		clips.pop_back()
		var breaches := MatchReportClips.evaluate(events, clips, "ENG-MCI1", away, 3, 2)
		var ids: Array = []
		for item in breaches:
			ids.append(str(item.get("id", "")))
		assert_true(ids.has(MatchReportConstraints.ID_CLIP_COUNT),
			"seed %d missed a short clip list (got %s)" % [seed, str(ids)])
		assert_true(ids.has(MatchReportConstraints.ID_CLIP_SCORE),
			"seed %d missed the score shortfall (got %s)" % [seed, str(ids)])


func test_seeded_auto_fixtures_keep_their_clips_on_the_scoreline() -> void:
	var season := _fresh("clips_fuzz")
	var days := 0
	while days < 2 and season.matches_remaining() > 0:
		var settled := season.advance()
		if bool(settled.get("complete", false)):
			break
		days += 1
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"the settled save reported %s" % JSON.stringify(report.get("breaches")))
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played';").get("n", 0))
	assert_gt(played, 0, "the fuzz settled no fixtures to check")


func _build_clips(fixture_id: String, events: Array, home: String) -> Array:
	var rows: Array = []
	var score := [0, 0]
	for e in LeagueHighlights.goal_rows(events):
		if str(e.get("club_id", "")) == home:
			score[0] += 1
		else:
			score[1] += 1
		rows.append({
			"fixture_id": fixture_id, "goal_index": rows.size(),
			"minute": int(e.get("minute", 0)), "club_id": str(e.get("club_id", "")),
			"score": [int(score[0]), int(score[1])],
		})
	return rows


func test_a_tie_leg_draws_its_goals_and_extra_time_like_any_auto_fixture() -> void:
	var xi := _xi()
	for seed in range(1, SEEDS + 1):
		for extra in [0, 1, 2]:
			var goals := 3
			var events := MatchEvents.side(seed, "fuzz-TIE", "ENG-MCI1", xi, goals, extra)
			var counted := 0
			var beyond := 0
			var known := {}
			for p in xi:
				known[str(p["id"])] = true
			for e in events:
				assert_true(known.has(str(e["player_id"])),
					"a tie event named an outsider at seed %d" % seed)
				if str(e["kind"]) == "goal":
					counted += 1
					if int(e["minute"]) > 90:
						beyond += 1
			assert_eq(counted, goals, "the tie leg's goals do not number its score at seed %d" % seed)
			assert_eq(beyond, extra, "the tie leg's extra-time goals were mis-stamped at seed %d" % seed)


func _own_goal_pair() -> Dictionary:
	return {
		"home": "ENG-MCI1", "away": "ENG-BUR1",
		"hxi": StrongestXI.pick(TeamData.get_team("ENG-MCI1")),
		"axi": StrongestXI.pick(TeamData.get_team("ENG-BUR1")),
	}


func _own_goal_report(seed: int, pair: Dictionary, fixture_id: String) -> Array:
	var events: Array = []
	events.append_array(MatchEvents.side(seed + 11, fixture_id, str(pair["home"]),
		pair["hxi"], 4))
	events.append_array(MatchEvents.side(seed + 23, fixture_id, str(pair["away"]),
		pair["axi"], 3))
	return MatchEvents.promote_own_goals(events, seed, fixture_id, str(pair["home"]),
		str(pair["away"]), pair["hxi"], pair["axi"])


func test_every_seeded_own_goal_tag_is_lawful() -> void:
	var pair := _own_goal_pair()
	var marked := 0
	var roles := {}
	var clubs := {}
	for p in pair["hxi"]:
		roles[str(p["id"])] = str(p["role"])
		clubs[str(p["id"])] = str(pair["home"])
	for p in pair["axi"]:
		roles[str(p["id"])] = str(p["role"])
		clubs[str(p["id"])] = str(pair["away"])
	for seed in range(1, SEEDS + 1):
		var events := _own_goal_report(seed, pair, "fuzz-OG")
		var goals := 0
		for e in events:
			if str(e["kind"]) != "goal":
				continue
			goals += 1
			if not bool(e.get("own_goal", false)):
				continue
			marked += 1
			var gaining := str(e["club_id"])
			var conceding := str(pair["away"]) if gaining == str(pair["home"]) \
				else str(pair["home"])
			assert_false(bool(e.get("penalty", false)),
				"an own goal was also a penalty at seed %d" % seed)
			assert_in(str(roles.get(str(e["player_id"]), "")),
				["GK", "CB", "LCB", "RCB", "LB", "RB"],
				"the tagged man was not a defender at seed %d" % seed)
			assert_eq(str(clubs.get(str(e["player_id"]), "")), conceding,
				"the tagged man did not play for the conceding side at seed %d" % seed)
		assert_eq(goals, 7, "an own-goal tag moved the goal count at seed %d" % seed)
	assert_gt(marked, 0, "no seed ever marked an own goal")


func test_every_seeded_own_goal_tag_is_repeatable() -> void:
	var pair := _own_goal_pair()
	for seed in range(1, SEEDS + 1):
		var a := _own_goal_report(seed, pair, "fuzz-OG-REPLAY")
		var b := _own_goal_report(seed, pair, "fuzz-OG-REPLAY")
		assert_eq(a.size(), b.size(), "one seed produced two reports at seed %d" % seed)
		for i in range(mini(a.size(), b.size())):
			assert_eq(bool(a[i].get("own_goal", false)), bool(b[i].get("own_goal", false)),
				"an own-goal tag drifted at seed %d" % seed)
			assert_eq(str(a[i]["player_id"]), str(b[i]["player_id"]),
				"the tagged man drifted at seed %d" % seed)


func test_every_seeded_own_goal_assist_belongs_to_the_benefiting_side() -> void:
	var pair := _own_goal_pair()
	var clubs := {}
	for p in pair["hxi"]:
		clubs[str(p["id"])] = str(pair["home"])
	for p in pair["axi"]:
		clubs[str(p["id"])] = str(pair["away"])
	var assisted := 0
	for seed in range(1, SEEDS + 1):
		for e in _own_goal_report(seed, pair, "fuzz-OG-ASSIST"):
			if str(e["kind"]) != "goal" or not bool(e.get("own_goal", false)):
				continue
			var helper := str(e.get("assist_id", ""))
			if helper == "":
				continue
			assisted += 1
			assert_eq(str(clubs.get(helper, "")), str(e["club_id"]),
				"the own-goal assist came from the wrong side at seed %d" % seed)
	assert_gt(assisted, 0, "no own goal carried an assist to check")
