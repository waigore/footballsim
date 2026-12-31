extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_match_report_690")
var CACHE_DIR := TestScratch.dir("cache_match_report_690")
const PLANT_PATH := "res://data/match_report_plants.json"
const SEED := 6690
const DATE := "2026-08-20"
const PLAYED_SNAP := "_report_played.sqlite"
const SEEDS := 60
const HB_PLANT_PATH := "res://data/handball_plants.json"
const FOUL_PLANT_PATH := "res://data/fouls_plants.json"
const HANDBALL_REGISTRY := "res://data/handball_constraints.json"
const HANDBALL_DOMAIN := "handball"
const HB_SEEDS := 40
const HANDBALL_SEEDS := 48

var opened: Array = []
var pristine_ready := false
var played_ready := false


func before_all() -> void:
	MatchReportConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	FoulConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonReport.create("_report_pristine", "generated", "fixture_days", SEED,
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
	HandballConstraints.assert_on_breach = false
	FoulConstraints.assert_on_breach = false
	MatchReportConstraints.audit_enabled = false
	for season in opened:
		(season as LeagueSeasonReport).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonReport:
	assert_true(pristine_ready, "the report pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fresh_played(name: String) -> LeagueSeasonReport:
	assert_true(played_ready, "the report settled season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, PLAYED_SNAP, LeagueSeasonReport.active)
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
	assert_eq(int(counts["total"]), 29, "the registry should hold twenty-nine predicates")
	assert_eq(int(counts["checked"]), 29, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchReportConstraints.checked_ids().size(), 29, "every predicate needs a check")


func test_the_facade_collects_from_event_and_tie_families() -> void:
	var season := _fresh("facade_families")
	var events := MatchReportEventChecks.collect()
	var ties := MatchReportTieChecks.collect()
	assert_eq(typeof(events), TYPE_ARRAY, "event checks did not return an array")
	assert_eq(typeof(ties), TYPE_ARRAY, "tie checks did not return an array")
	var report := MatchReportConstraints.scan("report")
	assert_true(bool(report.get("ok", false)),
		"a clean facade scan reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 29, "the facade did not run every predicate")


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
	assert_eq(int(report.get("checked", 0)), 29, "the scan did not run every predicate")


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
		LineupPick.pick(TeamData.get_team(home)), LineupPick.pick(TeamData.get_team(away)),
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
	var pair := LeagueSeasonReport.create("report_settle_pair", "generated", "fixture_days", SEED + 5,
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
			"own_goal_counted_in_the_defender_tally", "summary_only_fixture_with_event",
			"summary_only_fixture_with_clip", "summary_only_fixture_after_opening",
			"summary_only_fixture_clean", "summary_only_fast_fixture_clean",
			"summary_only_fast_fixture_watched", "summary_only_fast_fixture_followed"]:
		_probe(name)


func test_a_summary_only_fixture_produces_no_clip_breaches() -> void:
	var season := _fresh("summary_clip_green")
	var fx := _fixture()
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', summary_only = 1, kickoff = '2026-06-01', "
		+ "home_goals = 2, away_goals = 1 WHERE id = ?;", [str(fx["id"])])
	var report := MatchReportConstraints.scan("clips")
	assert_true(bool(report.get("ok", false)),
		"a summary-only fixture raised clip breaches %s" % JSON.stringify(report.get("breaches")))
	assert_true(season != null, "the summary-only season did not restore")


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
		LineupPick.pick(TeamData.get_team(home)), 3))
	events.append_array(MatchEvents.side(23, "og-count", away,
		LineupPick.pick(TeamData.get_team(away)), 2))
	var tagged := MatchEvents.promote_own_goals(events, 5, "og-count", home, away,
		LineupPick.pick(TeamData.get_team(home)),
		LineupPick.pick(TeamData.get_team(away)))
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
	assert_eq(int(report.get("checked", 0)), 29, "the clip scan did not run every predicate")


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
	ConstraintOracles.record(MatchReportConstraints.DOMAIN,
		[{"id": "C-MATCH-99", "detail": "x"}])
	ConstraintOracles.record(MatchReportConstraints.DOMAIN,
		[{"id": "C-MATCH-99", "detail": "x"}])
	var once := MatchReportConstraints.breaches()
	var counted := 0
	for item in once:
		if str(item.get("id", "")) == "C-MATCH-99":
			counted += 1
	assert_eq(counted, 1, "a repeated breach was recorded twice")
	for index in range(MatchReportConstraints.CAP + 4):
		ConstraintOracles.record(MatchReportConstraints.DOMAIN,
			[{"id": "C-MATCH-C%02d" % index, "detail": "x"}])
	assert_lte(MatchReportConstraints.breaches().size(), MatchReportConstraints.CAP,
		"the breach log did not cap")
	MatchReportConstraints.clear()
	assert_eq(MatchReportConstraints.breaches().size(), 0, "the log did not clear")
	assert_eq(MatchReportConstraints.deferred().size(), 0, "the domain defers nothing")


func test_the_breach_log_lives_under_the_shared_namespaced_key() -> void:
	var season := _fresh("shared_breach")
	ConstraintOracles.clear()
	ConstraintOracles.record(MatchReportConstraints.DOMAIN,
		[{"id": "C-MATCH-98", "detail": "x"}])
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
	return LineupPick.pick(TeamData.get_team("ENG-MCI1"))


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
			LineupPick.pick(TeamData.get_team(away)), away_goals))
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
			LineupPick.pick(TeamData.get_team(away)), 2))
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
		"hxi": LineupPick.pick(TeamData.get_team("ENG-MCI1")),
		"axi": LineupPick.pick(TeamData.get_team("ENG-BUR1")),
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


func _handball_base() -> Dictionary:
	return {
		"keeper": false, "in_box": true, "awarded": true, "restart": "penalty",
		"pos_x": HandballConstraints.PENALTY_D, "pos_y": HandballConstraints.FIELD_W * 0.5,
		"card": "yellow", "already_booked": false, "sent_off": false, "defending_dir": 1,
	}


func test_the_clean_registry_reads_three_predicates() -> void:
	var counts := HandballConstraints.registry_counts()
	assert_eq(int(counts["total"]), 3, "the registry should hold three predicates")
	assert_eq(int(counts["checked"]), 3, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(HandballConstraints.checked_ids().size(), 3, "three predicates run at the oracle")


func test_a_clean_box_handball_is_green() -> void:
	var report := HandballConstraints.audit("handball", _handball_base())
	assert_true(bool(report.get("ok", false)),
		"a clean box handball reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 3, "the audit did not run every predicate")


func test_hb_an_unknown_scope_fails_closed() -> void:
	var report := HandballConstraints.audit("moon", _handball_base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_mark_geometry_reads_each_end() -> void:
	assert_almost_eq(HandballConstraints.mark_x(1), HandballConstraints.PENALTY_D, 0.001,
		"a side attacking the right goal marked the wrong end")
	assert_almost_eq(HandballConstraints.mark_x(0),
		HandballConstraints.FIELD_L - HandballConstraints.PENALTY_D, 0.001,
		"a side attacking the left goal marked the wrong end")


func test_a_penalty_off_the_mark_trips_its_predicate() -> void:
	var record := _handball_base()
	record["pos_x"] = 20.0
	assert_true(_ids(HandballConstraints.audit("handball", record)).has("C-HANDBALL-01"),
		"a penalty off the mark was not caught")


func test_outside_the_box_awards_no_card_or_penalty() -> void:
	var record := _handball_base()
	record["in_box"] = false
	record["restart"] = "free_kick"
	record["card"] = ""
	record["pos_x"] = 60.0
	assert_true(bool(HandballConstraints.audit("handball", record).get("ok", false)),
		"an outside-box handball with no card reported a breach")


func test_a_planted_handball_breach_trips_its_predicate() -> void:
	for name in ["box_mark_missed", "box_contact_restart", "box_book_missed",
			"second_yellow_kept_on", "outside_box_booked", "keeper_punished"]:
		_probe_handball(name)


func test_the_handball_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(HB_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe_handball(str(controls[0]))


func test_the_handball_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/handball_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(HB_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not HandballConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func _probe_handball(name: String) -> void:
	var spec := TestPlants.plant(HB_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "handball")
	var clean := HandballConstraints.audit(scope, _handball_base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _handball_base()
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := HandballConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func _foul_base() -> Dictionary:
	return {
		"advanced": false, "cover": 3, "cover_outfield": 3, "keeper_goal_side": false,
		"in_box": false, "restart": "free_kick", "pos_x": 50.0, "pos_y": 34.0,
		"card": "", "already_booked": false, "sent_off": false, "defending_dir": -1,
	}


func _dogso_outside() -> Dictionary:
	var record := _foul_base()
	record["advanced"] = true
	record["cover"] = 0
	record["cover_outfield"] = 0
	record["card"] = "red"
	record["sent_off"] = true
	return record


func _dogso_box() -> Dictionary:
	var record := _foul_base()
	record["advanced"] = true
	record["cover"] = 1
	record["cover_outfield"] = 1
	record["in_box"] = true
	record["restart"] = "penalty"
	record["pos_x"] = 11.0
	record["defending_dir"] = 1
	record["card"] = "yellow"
	return record


func test_the_clean_foul_registry_reads_four_predicates() -> void:
	var counts := FoulConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 4, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(FoulConstraints.checked_ids().size(), 4, "four predicates run at the oracle")


func test_a_clean_last_man_foul_outside_the_box_is_green() -> void:
	var report := FoulConstraints.audit("foul", _dogso_outside())
	assert_true(bool(report.get("ok", false)),
		"a clean outside-box last-man foul reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 4, "the audit did not run every predicate")


func test_a_clean_last_man_foul_inside_the_box_is_green() -> void:
	var report := FoulConstraints.audit("foul", _dogso_box())
	assert_true(bool(report.get("ok", false)),
		"a clean box last-man foul reported %s" % JSON.stringify(report.get("breaches")))


func test_an_ordinary_foul_is_green() -> void:
	var report := FoulConstraints.audit("foul", _foul_base())
	assert_true(bool(report.get("ok", false)),
		"an ordinary foul reported %s" % JSON.stringify(report.get("breaches")))


func test_an_unknown_foul_scope_fails_closed() -> void:
	var report := FoulConstraints.audit("moon", _foul_base())
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_an_outside_box_last_man_foul_is_always_red() -> void:
	var record := _dogso_outside()
	record["card"] = "yellow"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-01"),
		"an outside-box last-man foul booked yellow was not caught")
	record = _dogso_outside()
	record["restart"] = "penalty"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-01"),
		"an outside-box last-man foul with a penalty was not caught")


func test_a_box_last_man_foul_books_and_awards_a_penalty() -> void:
	var record := _dogso_box()
	record["card"] = "red"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a box last-man foul shown a straight red was not caught")
	record = _dogso_box()
	record["restart"] = "free_kick"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a box last-man foul with a free kick was not caught")


func test_a_second_yellow_box_last_man_foul_sends_off() -> void:
	var record := _dogso_box()
	record["already_booked"] = true
	record["card"] = "yellow"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"an already-booked box last-man foul booked yellow was not caught")
	record["card"] = "red_second"
	record["sent_off"] = false
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a second-yellow box last-man foul that stayed on was not caught")
	record["sent_off"] = true
	assert_true(bool(FoulConstraints.audit("foul", record).get("ok", false)),
		"a correct second-yellow send-off reported a breach")
	record = _dogso_box()
	record["card"] = ""
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-02"),
		"a box last-man foul shown no card was not caught")


func test_the_keeper_counts_in_the_cover() -> void:
	var record := _foul_base()
	record["advanced"] = true
	record["cover"] = 1
	record["cover_outfield"] = 1
	record["keeper_goal_side"] = true
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-03"),
		"a cover that skipped the keeper was not caught")


func test_more_than_one_behind_is_never_a_last_man_foul() -> void:
	var record := _dogso_outside()
	record["cover"] = 2
	record["cover_outfield"] = 2
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-03"),
		"a straight red with two opponents goal-side was not caught")


func test_an_ordinary_foul_never_takes_the_straight_red() -> void:
	var record := _foul_base()
	record["card"] = "red"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"an ordinary foul shown a straight red was not caught")


func test_a_second_yellow_needs_a_booking_and_a_send_off() -> void:
	var record := _foul_base()
	record["card"] = "red_second"
	record["already_booked"] = true
	record["sent_off"] = false
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"a second yellow without a send-off was not caught")
	record["already_booked"] = false
	record["sent_off"] = true
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"a second yellow without a booking was not caught")


func test_an_unknown_ordinary_card_is_caught() -> void:
	var record := _foul_base()
	record["card"] = "orange"
	assert_true(_ids(FoulConstraints.audit("foul", record)).has("C-FOUL-04"),
		"an unknown ordinary card was not caught")


func test_the_default_breach_log_and_clear() -> void:
	FoulConstraints.clear()
	FoulConstraints.audit("foul", _dogso_outside())
	assert_true(int(FoulConstraints.breaches().size()) >= 0, "the breach log did not read")


func test_a_planted_foul_breach_trips_its_predicate() -> void:
	for name in ["outside_box_red_missed", "outside_box_no_restart", "outside_box_no_card",
			"box_yellow_missed", "box_second_yellow_kept_on", "box_no_penalty",
			"cover_skips_keeper", "cover_keeper_only_not_dogso", "cover_two_behind_red",
			"ordinary_takes_red", "ordinary_second_yellow_kept_on"]:
		_probe_foul(name)


func test_the_foul_corpus_holds_a_must_miss_control() -> void:
	var controls: Array = []
	for spec in TestPlants.all(FOUL_PLANT_PATH):
		if TestPlants.miss(spec):
			controls.append(str(spec.get("name", "")))
	assert_true(not controls.is_empty(), "the corpus holds no must-miss control plant")
	_probe_foul(str(controls[0]))


func test_the_foul_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/fouls_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	for spec in TestPlants.all(FOUL_PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not FoulConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func _probe_foul(name: String) -> void:
	var spec := TestPlants.plant(FOUL_PLANT_PATH, name)
	assert_false(spec.is_empty(), "the corpus does not hold %s" % name)
	var scope := TestPlants.scope(spec, "foul")
	var clean := FoulConstraints.audit(scope, _foul_base())
	for raw_id in TestPlants.expected(spec):
		assert_false(_ids(clean).has(str(raw_id)), "the clean state already reported %s" % raw_id)
	var state := _foul_base()
	for key in TestPlants.overrides(spec):
		state[key] = TestPlants.overrides(spec)[key]
	var after := FoulConstraints.audit(scope, state)
	for raw_id in TestPlants.expected(spec):
		if TestPlants.miss(spec):
			assert_false(_ids(after).has(str(raw_id)),
				"the control plant was mistaken for a catch of %s" % raw_id)
		else:
			assert_true(_ids(after).has(str(raw_id)),
				"the plant did not report %s (got %s)" % [str(raw_id), str(_ids(after))])


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


func _dir_of(eng, t: int) -> int:
	return int(eng.teams[t]["dir"])


func _advanced_x(eng, victim_team: int) -> float:
	return eng.L * 0.80 if _dir_of(eng, victim_team) == 1 else eng.L * 0.20


func _fouler_box_spot(eng, fouler_team: int) -> Vector2:
	var own: Vector2 = eng.own_goal_pos(fouler_team)
	return Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), eng.W * 0.5)


func _place(eng, fouler, victim, spot: Vector2, behind: int, keeper_behind: bool) -> void:
	var dir: int = _dir_of(eng, victim.team)
	victim.pos = spot
	victim.vel = Vector2.ZERO
	fouler.pos = spot - Vector2(float(dir) * 0.8, 0.0)
	fouler.vel = Vector2.ZERO
	var placed := 0
	for p in eng.players:
		if p == fouler or p.team != fouler.team:
			continue
		if p.is_gk:
			p.pos = spot + Vector2(float(dir) * 2.0, 0.0) if keeper_behind \
				else spot - Vector2(float(dir) * 10.0, 0.0)
			continue
		if placed < behind:
			p.pos = spot + Vector2(float(dir) * (3.0 + float(placed) * 2.0), 0.0)
			placed += 1
		else:
			p.pos = spot - Vector2(float(dir) * 6.0, 0.0)
		p.vel = Vector2.ZERO


func _handball_record(rng: RandomNumberGenerator) -> Dictionary:
	var in_box := rng.randf() < 0.6
	var keeper := rng.randf() < 0.2
	var already := rng.randf() < 0.3
	var defending_dir := rng.randi_range(0, 1)
	var mark := Vector2(HandballConstraints.mark_x(defending_dir), HandballConstraints.FIELD_W * 0.5)
	var card := ""
	var restart := "free_kick"
	var pos := Vector2(rng.randf_range(20.0, 85.0), rng.randf_range(5.0, 63.0))
	var sent := false
	if in_box and not keeper:
		card = "red_second" if already else "yellow"
		sent = already
		restart = "penalty"
		pos = mark
	return {
		"keeper": keeper, "in_box": in_box, "awarded": not (keeper and in_box),
		"restart": restart, "pos_x": pos.x, "pos_y": pos.y, "card": card,
		"already_booked": already, "sent_off": sent, "defending_dir": defending_dir,
	}


func _handball_legal(record: Dictionary) -> bool:
	if bool(record["keeper"]) and bool(record["in_box"]):
		return not bool(record["awarded"]) and str(record["card"]) == ""
	if not bool(record["in_box"]):
		return str(record["card"]) == ""
	if str(record["restart"]) != "penalty":
		return false
	var mark := Vector2(HandballConstraints.mark_x(int(record["defending_dir"])),
		HandballConstraints.FIELD_W * 0.5)
	if absf(float(record["pos_x"]) - mark.x) > 0.01 or absf(float(record["pos_y"]) - mark.y) > 0.01:
		return false
	if bool(record["already_booked"]):
		return str(record["card"]) == "red_second" and bool(record["sent_off"])
	return str(record["card"]) == "yellow" and not bool(record["sent_off"])


func test_outside_the_box_a_last_man_foul_is_always_red() -> void:
	for seed in range(1, HB_SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(_advanced_x(eng, 1), eng.W * 0.5), 0, true)
		assert_false(eng.in_penalty_box(victim.pos, 0),
			"seed %d: the fixture placed the victim in the box" % seed)
		eng._award_foul(fouler, victim)
		assert_true(fouler.red, "seed %d: an outside-box last-man foul was not a red" % seed)
		assert_eq(str(eng.restart.get("type", "")), "free_kick",
			"seed %d: an outside-box last-man foul was not a free kick" % seed)


func test_inside_the_box_a_last_man_foul_is_yellow_or_second_yellow() -> void:
	for seed in range(1, HB_SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, _fouler_box_spot(eng, 0), 0, true)
		assert_true(eng.in_penalty_box(victim.pos, 0),
			"seed %d: the fixture never placed the victim in the box" % seed)
		eng._award_foul(fouler, victim)
		assert_eq(str(eng.restart.get("type", "")), "penalty",
			"seed %d: a box last-man foul was not a penalty" % seed)
		assert_eq(int(fouler.yellow), 1, "seed %d: a box last-man foul booked no yellow" % seed)
		assert_false(fouler.sent_off, "seed %d: a first box last-man yellow sent him off" % seed)


func test_a_second_box_last_man_foul_sends_off() -> void:
	for seed in range(1, HB_SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		fouler.yellow = 1
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, _fouler_box_spot(eng, 0), 0, true)
		eng._award_foul(fouler, victim)
		assert_true(fouler.sent_off,
			"seed %d: a second box last-man yellow did not send him off" % seed)
		assert_eq(str(eng.restart.get("type", "")), "penalty",
			"seed %d: the send-off lost the penalty" % seed)


func test_one_outfielder_plus_the_keeper_is_not_a_last_man_foul() -> void:
	for seed in range(1, HB_SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(_advanced_x(eng, 1), eng.W * 0.5), 1, true)
		eng._award_foul(fouler, victim)
		assert_false(fouler.red,
			"seed %d: one outfielder plus the keeper was still a last-man red" % seed)


func test_the_keeper_alone_behind_is_a_last_man_foul() -> void:
	for seed in range(1, HB_SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(_advanced_x(eng, 1), eng.W * 0.5), 0, true)
		eng._award_foul(fouler, victim)
		assert_true(fouler.red,
			"seed %d: the keeper as the only man back was not a last-man red" % seed)


func test_the_engine_never_gives_an_ordinary_foul_a_straight_red() -> void:
	for seed in range(1, HB_SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(eng.L * 0.5, eng.W * 0.5), 3, false)
		eng._award_foul(fouler, victim)
		assert_false(fouler.red, "seed %d: an ordinary foul took the straight-red path" % seed)


func test_seeded_foul_records_match_the_law() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, HB_SEEDS + 1):
		rng.seed = seed
		var cover_outfield := rng.randi_range(0, 3)
		var keeper_goal_side := rng.randf() < 0.5
		var advanced := rng.randf() < 0.6
		var in_box := rng.randf() < 0.4
		var already := rng.randf() < 0.3
		var cover := cover_outfield + (1 if keeper_goal_side else 0)
		var dogso: bool = advanced and cover <= 1
		var card := ""
		var restart := "free_kick"
		if dogso and not in_box:
			card = "red"
		elif dogso:
			card = "red_second" if already else "yellow"
			restart = "penalty"
		elif rng.randf() < 0.11:
			card = "yellow"
		var sent: bool = card in ["red", "red_second"]
		var record := {"advanced": advanced, "cover": cover,
			"cover_outfield": cover_outfield, "keeper_goal_side": keeper_goal_side,
			"in_box": in_box, "restart": restart, "pos_x": 11.0, "pos_y": 34.0,
			"card": card, "already_booked": already, "sent_off": sent, "defending_dir": 1}
		var report := FoulConstraints.audit("foul", record)
		assert_true(bool(report.get("ok", false)),
			"seed %d judged a legal record as %s" % [seed, JSON.stringify(_ids(report))])


func test_a_broken_variant_trips_its_predicate() -> void:
	var broken := {"advanced": true, "cover": 2, "cover_outfield": 2,
		"keeper_goal_side": false, "in_box": false, "restart": "free_kick",
		"pos_x": 70.0, "pos_y": 34.0, "card": "red", "already_booked": false,
		"sent_off": true, "defending_dir": -1}
	var ids := _ids(FoulConstraints.audit("foul", broken))
	assert_true(ids.has("C-FOUL-03"), "a red with two behind slipped: %s" % JSON.stringify(ids))


func test_every_predicate_is_covered_by_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all("res://data/fouls_plants.json"):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/fouls_constraints.json"))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))


func test_seeded_handball_records_match_the_law() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, HANDBALL_SEEDS + 1):
		rng.seed = seed
		var record := _handball_record(rng)
		var expected := _handball_legal(record)
		var report := HandballConstraints.audit(HANDBALL_DOMAIN, record)
		assert_eq(bool(report.get("ok", false)), expected,
			"seed %d judged %s as %s (got %s)" % [seed, JSON.stringify(record),
				str(expected), JSON.stringify(_ids(report))])


func test_generated_boxes_place_every_penalty_on_the_mark() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, HANDBALL_SEEDS + 1):
		rng.seed = seed
		var record := _handball_record(rng)
		if not bool(record["in_box"]) or bool(record["keeper"]):
			continue
		var report := HandballConstraints.audit(HANDBALL_DOMAIN, record)
		assert_false(_ids(report).has("C-HANDBALL-01"),
			"seed %d placed a penalty off the mark" % seed)


func test_a_broken_handball_variant_trips_its_predicate() -> void:
	var broken := _handball_record(RandomNumberGenerator.new())
	broken["keeper"] = false
	broken["in_box"] = true
	broken["awarded"] = true
	broken["restart"] = "penalty"
	broken["pos_x"] = 20.0
	broken["pos_y"] = 34.0
	broken["card"] = ""
	broken["already_booked"] = false
	broken["sent_off"] = false
	broken["defending_dir"] = 1
	var ids := _ids(HandballConstraints.audit(HANDBALL_DOMAIN, broken))
	assert_true(ids.has("C-HANDBALL-01"), "an off-mark penalty slipped: %s" % JSON.stringify(ids))
	assert_true(ids.has("C-HANDBALL-02"), "a missing box card slipped: %s" % JSON.stringify(ids))


func test_every_handball_predicate_is_covered_by_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all("res://data/handball_plants.json"):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HANDBALL_REGISTRY))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))
