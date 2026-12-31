extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_midseason_catchup")
var CACHE_DIR := TestScratch.dir("cache_midseason_catchup")
var opened: Array = []


func before_all() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _begin(name: String, mode: String, wanted: Array, cups: bool, countries: Array,
		uefa: bool, conmebol: bool, afc: bool, epoch: String, seed: int,
		budget_usec: int = LeagueBusyJob.BUDGET_USEC) -> Dictionary:
	var job = MidseasonTestFixture.begin_epoch(name, mode, wanted, cups, countries, uefa,
		conmebol, afc, epoch, seed)
	var worst := 0
	while not job.finished():
		var t0 := Time.get_ticks_usec()
		job.step(budget_usec)
		worst = maxi(worst, int(Time.get_ticks_usec() - t0) / 1000)
	if job.failed:
		return {"failed": true, "error": job.error, "worst": worst}
	var season = job.result
	opened.append(season)
	return {"failed": false, "season": season, "worst": worst,
		"summary": SeasonMidseasonCatchup.last_summary.duplicate(true)}


func _count(sql: String, binds: Array = []) -> int:
	var row := PLDatabase.row(sql, binds)
	for value in row.values():
		return int(value)
	return 0


func _fixture_case(season, opening: String) -> Dictionary:
	var alignment: Variant = JSON.parse_string(str(season.save.meta.get("season_alignment", "{}")))
	var midseason := {}
	if alignment is Dictionary:
		for cid in (alignment as Dictionary).keys():
			var info: Variant = (alignment as Dictionary)[cid]
			if info is Dictionary and str((info as Dictionary).get("mode", "")) == "midseason":
				midseason[str(cid)] = true
	var fixtures: Array = []
	for row in PLDatabase.rows(
			"SELECT f.id, f.competition_id, f.kickoff, f.status, f.summary_only, "
			+ "(SELECT COUNT(*) FROM match_event e WHERE e.fixture_id = f.id) AS events, "
			+ "(SELECT COUNT(*) FROM goal_highlight g WHERE g.fixture_id = f.id) AS clips "
			+ "FROM league_fixture f ORDER BY f.id;"):
		var fx: Dictionary = row
		fx["midseason"] = midseason.has(str(fx.get("competition_id", "")))
		fixtures.append(fx)
	var form_max := _count(
		"SELECT COALESCE(MAX(n), 0) AS n FROM (SELECT COUNT(*) AS n FROM player_form GROUP BY player_id);")
	var stats: Array = []
	for row in PLDatabase.rows(
			"SELECT player_id, goals, summary_goals FROM league_player_stat ORDER BY player_id "
			+ "LIMIT 50;"):
		var stat: Dictionary = row
		stat["expected_goals"] = int(stat.get("goals", 0))
		stat["expected_summary"] = int(stat.get("summary_goals", 0))
		stats.append(stat)
	return {"opening_date": opening, "fixtures": fixtures, "forms_max": form_max,
		"stats": stats, "deterministic": true}


func _assert_catchup_green(season, opening: String) -> void:
	var unplayed := _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' AND kickoff < ?;",
		[opening])
	assert_eq(unplayed, 0, "an unplayed fixture sits before the opening date")
	var clock := str(season.save.current_date())
	var expected_clock := opening
	var earliest := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
	if earliest.get("d", null) != null and str(earliest["d"]) > opening:
		expected_clock = str(earliest["d"])
	assert_eq(clock, expected_clock,
		"the opening clock does not sit on the earliest remaining unplayed fixture")
	var before_clock := _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' AND kickoff < ?;",
		[clock])
	assert_eq(before_clock, 0, "an unplayed fixture sits before the opening clock")
	var summary := _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played' AND summary_only = 1 "
		+ "AND kickoff < ?;", [opening])
	assert_true(summary > 0, "no pre-epoch fixtures were settled")
	var bad_mid := _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status = 'played' AND summary_only = 0 "
		+ "AND kickoff < ?;", [opening])
	assert_eq(bad_mid, 0, "a pre-epoch played fixture was not marked summary-only")
	var events := _count(
		"SELECT COUNT(*) AS n FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
		+ "WHERE f.summary_only = 1;")
	assert_eq(events, 0, "a summary-only fixture carries match events")
	var clips := _count(
		"SELECT COUNT(*) AS n FROM goal_highlight g JOIN league_fixture f "
		+ "ON f.id = g.fixture_id WHERE f.summary_only = 1;")
	assert_eq(clips, 0, "a summary-only fixture carries goal highlights")
	var quiet_news := _count(
		"SELECT COUNT(*) AS n FROM news_article a JOIN league_fixture f "
		+ "ON a.ref_kind = 'fixture' AND a.ref_id = f.id WHERE f.summary_only = 1;")
	assert_eq(quiet_news, 0, "the mid-season catch-up wrote news for a summary-only fixture")
	assert_false(NewsIngest.quiet, "the mid-season catch-up left news quiet")
	var bad_stats := _count(
		"SELECT COUNT(*) AS n FROM league_player_stat WHERE summary_goals <> goals;")
	assert_eq(bad_stats, 0, "a player stat total does not equal its attributed summary goals")
	var form_max := _count(
		"SELECT COALESCE(MAX(n), 0) AS n FROM (SELECT COUNT(*) AS n FROM player_form "
		+ "GROUP BY player_id);")
	assert_true(form_max <= PlayerForm.LIMIT, "a player kept more than five form rows")
	assert_false(PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'index' "
		+ "AND name = 'player_form_recent_idx';").is_empty(),
		"the catch-up left the player form index missing")
	var case := _fixture_case(season, opening)
	var report := LeagueSetupConstraints.scan("catchup", {"catchup_cases": [case]})
	assert_true(bool(report.get("ok", false)),
		"the catch-up payload scope reported %s" % JSON.stringify(report.get("breaches")))
	var match_report := MatchReportConstraints.scan("report")
	assert_true(bool(match_report.get("ok", false)),
		"the match report scope reported %s" % JSON.stringify(match_report.get("breaches")))


func test_a_july_league_catch_up_settles_fixtures_tables_form_and_stats() -> void:
	var built := _begin("Catch BSA July", "generated", ["BSA"], false, [], false, false, false,
		"europe", 6101)
	assert_false(bool(built.get("failed", false)), str(built.get("error", "")))
	var season = built["season"]
	var summary: Dictionary = built["summary"]
	assert_true(int(summary.get("settled", 0)) > 0, "the catch-up settled no fixture")
	assert_eq(int(summary.get("real_scores", 0)), 0,
		"a generated save claimed seeded real scores")
	assert_true(int(summary.get("fast_sim", 0)) > 0, "the catch-up ran no fast simulation")
	_assert_catchup_green(season, SeasonStart.epoch("europe"))
	var summary_fx := PLDatabase.row(
		"SELECT id FROM league_fixture WHERE summary_only = 1 ORDER BY id LIMIT 1;")
	assert_false(summary_fx.is_empty(), "the catch-up left no summary-only fixture")
	if not summary_fx.is_empty():
		var catchup_report: Dictionary = season.report(str(summary_fx["id"]))
		assert_true(bool(catchup_report.get("summary_only", false)),
			"a catch-up report lost its summary-only flag")
		assert_eq(str(catchup_report.get("summary_caption", "")), "CATCH-UP · SUMMARY",
			"a catch-up report lost its catch-up caption")
	var table_sql := (
		"SELECT club_id, played, won, drawn, lost, gf, ga, points, home_played, home_won, "
		+ "home_drawn, home_lost, home_gf, home_ga, away_played, away_won, away_drawn, "
		+ "away_lost, away_gf, away_ga FROM league_table WHERE competition_id = 'BSA' "
		+ "ORDER BY club_id;")
	var before := JSON.stringify(PLDatabase.rows(table_sql))
	season.record.standings.recompute()
	var after := JSON.stringify(PLDatabase.rows(table_sql))
	assert_eq(after, before, "the league table does not match the played fixtures")


func test_cup_and_continental_progression_stays_before_the_opening_clock() -> void:
	var countries: Array = MidseasonTestFixture.cup_countries()
	var built := _begin("Catch Mix July", "generated", ["PL", "BSA", "KL1"], true, countries,
		true, true, true, "europe", 6202)
	assert_false(bool(built.get("failed", false)), str(built.get("error", "")))
	var season = built["season"]
	var opening := SeasonStart.epoch("europe")
	_assert_catchup_green(season, opening)
	var alignment: Variant = JSON.parse_string(str(season.save.meta.get("season_alignment", "{}")))
	var midseason := {}
	if alignment is Dictionary:
		for cid in (alignment as Dictionary).keys():
			var info: Variant = (alignment as Dictionary)[cid]
			if info is Dictionary and str((info as Dictionary).get("mode", "")) == "midseason":
				midseason[str(cid)] = true
	for cid in midseason.keys():
		var kind := CompetitionRules.kind(str(cid))
		if kind == "league" or not LeagueCupActive.ids(season.save).has(cid):
			continue
		for raw_round in MidseasonTestFixture.cup_rounds(str(cid)):
			var rule: Dictionary = raw_round
			var date := str(rule.get("date", ""))
			if date == "" or date >= opening:
				continue
			var rid := str(rule.get("id", ""))
			var rounds := _count(
				"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = ? AND round_id = ?;",
				[str(cid), rid])
			assert_true(rounds > 0, "%s %s was not drawn before opening" % [str(cid), rid])
			var ties := _count(
				"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ?;",
				[str(cid), rid])
			assert_true(ties > 0, "%s %s has no ties before opening" % [str(cid), rid])
			var open_ties := _count(
				"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ? "
				+ "AND winner_club_id = '';", [str(cid), rid])
			assert_eq(open_ties, 0, "%s %s left a tie unsettled" % [str(cid), rid])
	assert_true(season.save.meta.has("season_start_epoch"), "the opening epoch was not stored")


func _dump(season) -> String:
	var parts: Array = []
	parts.append(JSON.stringify(PLDatabase.rows(
		"SELECT id, competition_id, kickoff, home_club_id, away_club_id, home_goals, "
		+ "away_goals, pens_home, pens_away, extra_time, tie_winner, status, summary_only "
		+ "FROM league_fixture ORDER BY id;")))
	parts.append(JSON.stringify(PLDatabase.rows(
		"SELECT competition_id, round_id, tie_index, home_club_id, away_club_id, "
		+ "winner_club_id, home_goals, away_goals, pens_home, pens_away, extra_time "
		+ "FROM cup_tie ORDER BY competition_id, round_id, tie_index;")))
	parts.append(JSON.stringify(PLDatabase.rows(
		"SELECT competition_id, round_id, position, status FROM cup_round "
		+ "ORDER BY competition_id, round_id;")))
	parts.append(JSON.stringify(PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY competition_id, club_id;")))
	parts.append(JSON.stringify(PLDatabase.rows(
		"SELECT * FROM league_player_stat ORDER BY player_id, competition_id, club_id;")))
	parts.append(JSON.stringify(PLDatabase.rows(
		"SELECT * FROM player_form ORDER BY player_id, fixture_id;")))
	parts.append(str(season.save.current_date()))
	parts.append(str(season.save.meta.get("season_alignment", "")))
	return "\n".join(PackedStringArray(parts))


func test_different_slice_budgets_give_the_same_catch_up() -> void:
	var countries: Array = MidseasonTestFixture.cup_countries()
	var first := _begin("Budget Tiny", "generated", ["PL", "BSA", "KL1"], true, countries, true,
		true, true, "europe", 6303, 500)
	assert_false(bool(first.get("failed", false)), str(first.get("error", "")))
	var first_season = first["season"]
	var first_dump := _dump(first_season)
	var first_summary: Dictionary = first["summary"]
	first_season.close()
	opened.erase(first_season)
	var second := _begin("Budget Wide", "generated", ["PL", "BSA", "KL1"], true, countries, true,
		true, true, "europe", 6303, 40000)
	assert_false(bool(second.get("failed", false)), str(second.get("error", "")))
	var second_season = second["season"]
	var second_dump := _dump(second_season)
	var second_summary: Dictionary = second["summary"]
	assert_eq(second_dump, first_dump, "the catch-up changed with the frame slice budget")
	for key in ["settled", "real_scores", "fast_sim", "queries"]:
		assert_eq(int(second_summary.get(key, -1)), int(first_summary.get(key, -2)),
			"the catch-up summary %s changed with the frame slice budget" % key)
	second_season.close()
	opened.erase(second_season)
	var job = MidseasonTestFixture.begin_epoch("Budget End", "generated", ["PL", "BSA", "KL1"],
		true, countries, true, true, true, "europe", 6303)
	var whole_season = job.run_to_end()
	assert_false(job.failed, str(job.error))
	opened.append(whole_season)
	var whole_summary: Dictionary = SeasonMidseasonCatchup.last_summary
	assert_eq(_dump(whole_season), first_dump, "run_to_end changed the catch-up result")
	for key in ["settled", "real_scores", "fast_sim", "queries"]:
		assert_eq(int(whole_summary.get(key, -1)), int(first_summary.get(key, -2)),
			"the catch-up summary %s changed under run_to_end" % key)


func test_real_scores_are_used_only_for_aligned_seasons() -> void:
	var built := _begin("Catch Real BSA", "real", ["BSA"], false, [], false, false, false,
		"europe", 6404)
	assert_false(bool(built.get("failed", false)), str(built.get("error", "")))
	var season = built["season"]
	var summary: Dictionary = built["summary"]
	assert_true(int(summary.get("settled", 0)) > 0, "the real catch-up settled no fixture")
	assert_true(int(summary.get("real_scores", 0)) > 0,
		"an aligned real save used no seeded score")
	assert_true(int(summary.get("fast_sim", 0)) > 0,
		"an aligned real save did not fast-sim its unplayed seed rows")
	assert_eq(int(summary.get("real_scores", 0)) + int(summary.get("fast_sim", 0)),
		int(summary.get("settled", 0)), "the real catch-up summary does not add up")
	season.close()
	opened.erase(season)
	var shifted := _begin("Catch Real PL Jan", "real", ["PL"], false, [], false, false, false,
		"south_america", 6405)
	assert_false(bool(shifted.get("failed", false)), str(shifted.get("error", "")))
	var shifted_summary: Dictionary = shifted["summary"]
	assert_true(int(shifted_summary.get("settled", 0)) > 0,
		"the shifted real catch-up settled no fixture")
	assert_eq(int(shifted_summary.get("real_scores", 0)), 0,
		"a shifted-back season used a seed score")
	assert_true(int(shifted_summary.get("fast_sim", 0)) > 0,
		"a shifted-back season ran no fast simulation")


func test_the_catch_up_step_owner_syncs_slice_metrics() -> void:
	var state := {"summary": {"queries": 0, "wall_ms": 0, "worst_slice_ms": 0}}
	SeasonMidseasonCatchupStep.sync_metrics(state, 11, 22, 33)
	assert_eq(int(state.get("queries", 0)), 11, "the catch-up step lost the slice query count")
	assert_eq(int(state.get("wall_ms", 0)), 22, "the catch-up step lost the slice wall time")
	assert_eq(int(state.get("worst_slice_ms", 0)), 33, "the catch-up step lost the worst slice")
	var summary: Dictionary = state["summary"]
	assert_eq(int(summary.get("queries", 0)), 11, "the catch-up summary lost the query count")
	assert_eq(int(summary.get("wall_ms", 0)), 22, "the catch-up summary lost the wall time")
	assert_eq(int(summary.get("worst_slice_ms", 0)), 33,
		"the catch-up summary lost the worst slice")
	assert_eq(int(SeasonMidseasonCatchup.last_summary.get("queries", 0)), 11,
		"the catch-up last summary lost the query count")
	var bare := {}
	SeasonMidseasonCatchupStep.sync_metrics(bare, 4, 5, 6)
	assert_eq(int(bare.get("queries", 0)), 4, "a bare catch-up state lost the query count")
	assert_eq(int(SeasonMidseasonCatchup.last_summary.get("worst_slice_ms", 0)), 6,
		"the last summary lost the worst slice")


func test_the_preload_and_league_stage_owners_advance_their_phases() -> void:
	var preload_state := {"setup": "ready", "cache": SeasonMidseasonCache.new(),
		"preload_chunks": [], "preload_index": 0}
	SeasonMidseasonPreload.step(preload_state)
	assert_true(bool(preload_state.get("preload_loaded", false)),
		"the preload owner did not finish loading its chunks")
	assert_eq(str(preload_state.get("phase", "")), "leagues",
		"the preload owner did not hand off to the league stage")
	assert_eq(int(preload_state.get("league_index", -1)), 0,
		"the preload owner did not reset the league stage index")
	var league_state := {"league_ids": [], "league_index": 0,
		"flush": SeasonMidseasonFlush.new(null), "tables_locked": true}
	SeasonMidseasonLeagueStage.step(league_state)
	assert_eq(str(league_state.get("phase", "")), "cups",
		"the league stage owner did not hand off to the cups stage")


func test_a_finished_league_advances_without_a_cleanup_flush_round() -> void:
	var state := {
		"league_ids": ["L1", "L2"], "league_index": 0, "league_current": "L1",
		"league_fixtures": [], "league_pos": 0, "league_split_checked": true,
	}
	SeasonMidseasonLeagueStage.step(state)
	assert_eq(int(state.get("league_index", -1)), 1,
		"a finished league did not advance to the next competition")
	assert_eq(str(state.get("league_current", "stale")), "",
		"a finished league kept its current competition id")


func test_player_form_keeps_the_latest_five_by_kickoff() -> void:
	var flush = SeasonMidseasonFlush.new(null)
	var player := "player-form-date"
	var rows := [
		["fx_z", "2026-01-01"], ["fx_b", "2026-01-02"], ["fx_c", "2026-01-03"],
		["fx_d", "2026-01-04"], ["fx_e", "2026-01-04"], ["fx_f", "2026-01-05"],
		["fx_a", "2026-01-06"],
	]
	for raw in rows:
		flush.add_form_line(player, str(raw[0]), str(raw[1]), 6.0, 0, 0,
			PlayerForm.RESULT_DRAW)
	var kept: Array = []
	for row in flush.forms.get(player, []):
		kept.append(str(row[1]))
	kept.sort()
	assert_eq(kept, ["fx_a", "fx_c", "fx_d", "fx_e", "fx_f"],
		"player form kept the wrong five matches by kickoff")
	var tied := "player-form-tie"
	for raw in [["fx_a", "2026-01-05"], ["fx_b", "2026-01-05"], ["fx_c", "2026-01-05"],
			["fx_d", "2026-01-05"], ["fx_e", "2026-01-05"], ["fx_f", "2026-01-05"]]:
		flush.add_form_line(tied, str(raw[0]), str(raw[1]), 6.0, 0, 0,
			PlayerForm.RESULT_DRAW)
	var tied_kept: Array = []
	for row in flush.forms.get(tied, []):
		tied_kept.append(str(row[1]))
	tied_kept.sort()
	assert_eq(tied_kept, ["fx_b", "fx_c", "fx_d", "fx_e", "fx_f"],
		"player form tie-break must use the fixture id")


func test_persistent_form_store_keeps_latest_five_matches_and_touched_goals() -> void:
	var store = SeasonMidseasonFormStore.new(3, true, {})
	var ids := PackedStringArray(["p1", "p2", "", "p3"])
	var defs := PackedByteArray([1, 0, 0, 1])
	var goals := PackedInt32Array([0, 0, 0, 0])
	goals[0] = 2
	goals[3] = 1
	var assists := PackedInt32Array([0, 0, 0, 0])
	assists[1] = 1
	for raw in [["fx_b", "2026-01-02"], ["fx_a", "2026-01-01"],
			["fx_d", "2026-01-04"], ["fx_c", "2026-01-03"], ["fx_e", "2026-01-05"],
			["fx_f", "2026-01-06"], ["fx_g", "2026-01-07"]]:
		store.add_team("club-a", ids, defs, str(raw[0]), str(raw[1]),
			PlayerForm.RESULT_WIN, true, goals, [0, 3], assists, [1])
	store.add_team("club-a", ids, defs, "fx_old", "2025-12-31",
		PlayerForm.RESULT_LOSS, false, goals, [0], assists, [])
	var matches: Array = store.clubs["club-a"]["matches"]
	assert_eq(matches.size(), PlayerForm.LIMIT, "the form store kept the wrong match count")
	var kept: Array = []
	for entry in matches:
		kept.append(str(entry[0]))
	assert_eq(kept, ["fx_c", "fx_d", "fx_e", "fx_f", "fx_g"],
		"the form store kept the wrong latest five matches")
	var latest: Array = matches[matches.size() - 1]
	assert_eq(Array(latest[5]), [0, 2, 3, 1],
		"the form store lost the touched goal pairs")
	assert_eq(Array(latest[6]), [1, 1],
		"the form store lost the touched assist pairs")


func test_stats_store_accumulates_goals_from_touched_indices() -> void:
	var stats = SeasonMidseasonStats.new(2)
	var ids := PackedStringArray(["p1", "p2", "p3"])
	var goals := PackedInt32Array([0, 0, 0])
	goals[0] = 2
	var assists := PackedInt32Array([0, 0, 0])
	assists[1] = 1
	stats.add_side("club-a", "BSA", ids, goals, [0], assists, [1])
	stats.add_side("club-a", "BSA", ids, goals, [0], assists, [1])
	stats.add_side("club-b", "BSA", ids, goals, [], assists, [])
	var line: Array = stats.lines["club-a|BSA"]
	assert_eq(int(line[3]), 2, "the stats store lost the appearance count")
	var totals: PackedInt32Array = line[4]
	var assist_totals: PackedInt32Array = line[5]
	assert_eq(int(totals[0]), 4, "the stats store lost the accumulated goals")
	assert_eq(int(totals[2]), 0, "the stats store counted an untouched player")
	assert_eq(int(assist_totals[1]), 2, "the stats store lost the accumulated assists")
	assert_eq(int((stats.lines["club-b|BSA"] as Array)[3]), 1,
		"the stats store lost a separate club line")


func test_fast_sampler_reuses_its_buffers_without_changing_results() -> void:
	var fresh := {}
	var reused := {}
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	for i in range(64):
		var lh := 0.35 + float(i % 11) * 0.17
		var la := 0.25 + float(i % 7) * 0.19
		var seed := 9000 + i * 131
		rng_a.seed = seed
		var first := SeasonMidseasonSampler._sample_bivar(fresh, rng_a, lh, la)
		rng_b.seed = seed
		var again := SeasonMidseasonSampler._sample_bivar(reused, rng_b, lh, la)
		assert_true(again == first, "the fast sampler changed with a repeated seed")
		assert_true(first.x >= 0 and first.x <= SeasonMidseasonSampler.MAX_GOALS,
			"the fast sampler returned an out-of-range home score")
		assert_true(first.y >= 0 and first.y <= SeasonMidseasonSampler.MAX_GOALS,
			"the fast sampler returned an out-of-range away score")


func test_pick_cum_skips_zero_weight_and_excluded_players() -> void:
	var weights := PackedFloat64Array([0.0, 0.4, 0.0, 0.6])
	var cum := PackedFloat64Array([0.0, 0.4, 0.4, 1.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(64):
		var picked := SeasonMidseasonSampler.pick_cum(rng, weights, cum, 1.0, 3)
		assert_eq(picked, 1, "pick_cum returned a zero-weight or excluded player")
	rng.seed = 78
	for i in range(64):
		var picked2 := SeasonMidseasonSampler.pick_cum(rng, weights, cum, 1.0, -1)
		assert_true(picked2 == 1 or picked2 == 3,
			"pick_cum returned a zero-weight player")
	assert_eq(SeasonMidseasonSampler.pick_cum(rng, PackedFloat64Array(), PackedFloat64Array(),
		0.0, -1), -1, "pick_cum invented a player from empty weights")


func test_write_batches_cover_full_and_remainder_chunks() -> void:
	var built := _begin("Write Batches", "generated", ["BSA"], false, [], false, false, false,
		"europe", 6606)
	assert_false(bool(built.get("failed", false)), str(built.get("error", "")))
	var fields: Array = SeasonMidseasonFlush.TABLE_FIELDS
	SeasonMidseasonWrite.fixtures([])
	SeasonMidseasonWrite.ties([])
	SeasonMidseasonWrite.tables([], fields)
	SeasonMidseasonWrite.stats([])
	SeasonMidseasonWrite.forms([])
	var fixture_rows: Array = []
	var tie_rows: Array = []
	var table_rows: Array = []
	var stat_rows: Array = []
	var form_rows: Array = []
	for i in range(2600):
		fixture_rows.append(["write-fx-%d" % i, "BSA", "", 1, 0, -1, -1, 0, "", ""])
		form_rows.append(["write-p-%d" % i, "write-fx-%d" % i, "2026-08-01", 0, 6.0, 0, 0,
			"draw"])
		stat_rows.append(["write-p-%d" % i, "BSA", "write-c-%d" % i, 0, 1, 0, 0, 0])
	for i in range(2300):
		tie_rows.append({"cid": "BSA", "round_id": "R1", "tie_index": i, "home_goals": 1,
			"away_goals": 0, "winner": "x", "pens_home": -1, "pens_away": -1, "extra_time": 0})
	for i in range(1000):
		var row := {"club": "write-c-%d" % i, "comp": "BSA", "season": 0}
		for field in fields:
			row[field] = 0
		table_rows.append(row)
	SeasonMidseasonWrite.fixtures(fixture_rows)
	SeasonMidseasonWrite.ties(tie_rows)
	SeasonMidseasonWrite.tables(table_rows, fields)
	SeasonMidseasonWrite.tables_additive(table_rows, fields)
	SeasonMidseasonWrite.stats(stat_rows)
	SeasonMidseasonWrite.forms(form_rows)
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_form WHERE player_id LIKE 'write-%';"),
		2600, "the batched form write lost rows")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_player_stat WHERE player_id LIKE "
		+ "'write-%';"), 2600, "the batched stat write lost rows")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_table WHERE club_id LIKE 'write-%';"),
		1000, "the batched table write lost rows")


func test_flush_slices_drain_batches_in_one_step() -> void:
	var built := _begin("Flush Slices", "generated", ["BSA"], false, [], false, false, false,
		"europe", 6711)
	assert_false(bool(built.get("failed", false)), str(built.get("error", "")))
	var season = built.get("season")
	season.save.ensure_open()
	var flush := SeasonMidseasonFlush.new(season.save, true)
	var defs := PackedByteArray()
	defs.resize(50)
	for club in range(20):
		var ids := PackedStringArray()
		for i in range(50):
			ids.append("slice-p-%d-%d" % [club, i])
		var goals := PackedInt32Array()
		goals.resize(ids.size())
		var assists := PackedInt32Array()
		assists.resize(ids.size())
		var club_id := "slice-club-%d" % club
		flush.stat_store.add_side(club_id, "BSA", ids, goals, [], assists, [])
		flush.form_store.add_team(club_id, ids, defs, "slice-fx-%d" % club, "2026-08-01",
			"win", false, goals, [], assists, [])
	flush.table_store.add_match("slice-club-0", "slice-club-1", "BSA", 1, 0, 3, 1)
	var state := {
		"flush": flush, "flush_ready": true, "deferred_done": true,
		"forms_pruned": true, "prizes_absorbed": true, "pending": true, "phase": "flush",
	}
	var before := PLDatabase.query_count
	var steps := 0
	while (not flush.table_store.rows.is_empty() or not flush.stat_store.lines.is_empty() \
			or not flush.form_store.clubs.is_empty()) and steps < 10:
		SeasonMidseasonCatchup._step_flush(state)
		steps += 1
	assert_eq(steps, 3, "a flush split a full batch across steps")
	assert_eq(PLDatabase.query_count - before, 3,
		"draining the tables, 1000 stat and 1000 form rows took extra writes")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_table WHERE club_id LIKE "
		+ "'slice-club-%';"), 2, "the table slice lost rows")
	assert_eq(_count("SELECT COUNT(*) AS n FROM league_player_stat WHERE player_id LIKE "
		+ "'slice-p-%';"), 1000, "the stats slice lost rows")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_form WHERE player_id LIKE "
		+ "'slice-p-%';"), 1000, "the form slice lost rows")
	PLDatabase.execute("DELETE FROM league_table WHERE club_id LIKE 'slice-club-%';")
	PLDatabase.execute("DELETE FROM league_player_stat WHERE player_id LIKE 'slice-p-%';")
	PLDatabase.execute("DELETE FROM player_form WHERE player_id LIKE 'slice-p-%';")


func _sampler_attr(eff: Vector2, comp: String, mean: Vector2) -> Array:
	var data: Array = []
	data.resize(15)
	for i in range(15):
		data[i] = 0
	data[8] = eff
	data[9] = comp
	data[10] = 11
	data[13] = Vector2(1.0, 1.0)
	data[14] = mean
	return data


func test_fast_sampler_exponents_match_poisson_side_exponents() -> void:
	var cache = SeasonMidseasonCache.new()
	var home := "home-x"
	var away := "away-x"
	var h := Vector2(90.0, 20.0)
	var a := Vector2(30.0, 90.0)
	var m := Vector2(60.0, 50.0)
	cache.attrs[home] = _sampler_attr(h, "BSA", m)
	cache.attrs[away] = _sampler_attr(a, "BSA", m)
	var state := {"cache": cache, "cond": 1.0, "season_seed": 4242}
	var fixture_hash := 987654
	var lh := clampf(SeasonMidseasonSampler.HOME_XG * exp(
		SeasonMidseasonSampler.ATT_K * ((h.x - m.x) + (m.y - a.y)) / 10.0), 0.05, 6.5)
	var la := clampf(SeasonMidseasonSampler.AWAY_XG * exp(
		SeasonMidseasonSampler.ATT_K * ((a.x - m.x) + (m.y - h.y)) / 10.0), 0.05, 6.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + fixture_hash
	var expected := SeasonMidseasonSampler._sample_bivar({}, rng, lh, la)
	var got := SeasonMidseasonSampler.sample_hash(state, fixture_hash, home, away)
	assert_eq(got, expected, "the fast sampler exponents diverged from the Poisson terms")


func test_tables_store_matches_standings_rank_with_locks_and_penalties() -> void:
	var store = SeasonMidseasonTables.new(4)
	var rules := {"win_points": 3, "draw_points": 1}
	store.add_match("c1", "c2", "BSA", 2, 1, 3, 1)
	store.add_match("c2", "c1", "BSA", 1, 1, 3, 1)
	store.add_side("c1", "BSA", 1, 0, 3, 1, "home")
	store.add_side("c3", "LL", 1, 1, 3, 1, "")
	store.add_side("c4", "LL", 0, 1, 3, 1, "away")
	var acc := {}
	for cid in ["c1", "c2"]:
		var row := {"club": cid, "comp": "BSA", "season": 4}
		for field in SeasonMidseasonTables.FIELDS:
			row[field] = 0
		acc[cid + "|BSA"] = row
	LeagueStandingsRank.tally_match(acc["c1|BSA"], acc["c2|BSA"], 2, 1, rules)
	LeagueStandingsRank.tally_match(acc["c2|BSA"], acc["c1|BSA"], 1, 1, rules)
	LeagueStandingsRank.tally(acc, "c1|BSA", 1, 0, rules, "home")
	var save = TestScratch.stray_save
	save.meta = {
		"slg_split_lock": JSON.stringify({"pts_delta": {"c1": -2, "nobody": 3}}),
		"split_lock_ll": JSON.stringify({"competition_id": "LL", "pts_delta": {"c4": 4}}),
	}
	store.apply_locks(save)
	store.subtract_points("c1|BSA", 1)
	LeagueStandingsLocks.apply_points(save, acc)
	acc["c1|BSA"]["points"] = int(acc["c1|BSA"]["points"]) - 1
	var keys: Array = ["c1|BSA", "c2|BSA"]
	var rows: Array = store.rows_for(keys, true)
	for i in range(keys.size()):
		var got: Dictionary = rows[i]
		var want: Dictionary = acc[keys[i]]
		assert_eq(str(got.get("club", "")), str(want.get("club", "")),
			"the table store lost the club for %s" % keys[i])
		assert_eq(int(got.get("season", -1)), 4,
			"the table store lost the season for %s" % keys[i])
		for field in SeasonMidseasonTables.FIELDS:
			assert_eq(int(got.get(field, -1)), int(want.get(field, -2)),
				"the table store field %s diverged for %s" % [field, keys[i]])
	assert_false(store.rows.has("c1|BSA"), "rows_for did not erase a flushed row")
	assert_false(store.meta.has("c1|BSA"), "rows_for did not erase a flushed metadata row")
	var ll_rows: Array = store.rows_for(["c3|LL", "c4|LL"], false)
	assert_eq(int((ll_rows[0] as Dictionary)["points"]), 1,
		"the table store lost a drawn side's points")
	assert_eq(int((ll_rows[1] as Dictionary)["points"]), 4,
		"the table store lost a locked points delta")
	assert_eq(int((ll_rows[1] as Dictionary)["away_lost"]), 1,
		"the table store lost the away loss count")
	assert_eq(int((ll_rows[1] as Dictionary)["away_ga"]), 1,
		"the table store lost the away goals against")
	store.clear()
	assert_eq(store.rows.size(), 0, "clear left table rows")
	assert_eq(store.meta.size(), 0, "clear left table metadata")
