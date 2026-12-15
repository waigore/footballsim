extends GdToolsTest


var opened: Array = []


func before_all() -> void:
	TestFriendliesFixture.open("friendlies_flows")
	assert_true(TestFriendliesFixture.ready(), "the friendlies pristine was not created")


func after_all() -> void:
	TestFriendliesFixture.close(opened)


func _fresh(name: String) -> LeagueSeason:
	var season := TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _friendly_ids() -> Array:
	return Friendlies.competition_ids()


func _comp_fixtures(cid: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY kickoff, id;", [cid])


func _first_league_date() -> String:
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id IN "
		+ "(SELECT competition_id FROM save_competition WHERE active = 1);")
	return str(row.get("d", "2026-08-15"))


func _min_friendly_date() -> String:
	var ids := _friendly_ids()
	if ids.is_empty():
		return ""
	var marks := ConstraintCommon.marks(ids.size())
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id IN ("
		+ marks + ");", ids)
	return str(row.get("d", ""))


func test_advance_to_date_does_not_skip_a_followed_friendly_window() -> void:
	var season := _fresh("toi_window")
	var first_league := _first_league_date()
	var window_end := Friendlies.window_end(season)
	var ids := _friendly_ids()
	var marks := ConstraintCommon.marks(ids.size())
	var row := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id IN (" + marks + ") "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 1;", ids)
	assert_false(row.is_empty(), "the save has no friendly fixture")
	var club := str(row["home_club_id"])
	assert_true(season.set_interest(club, true), "the club was not followed")
	var result: Dictionary = LeagueSeasonAdvance.to_date(season, first_league).run_to_end()
	assert_true(bool(result.get("stopped", false)),
		"advance to date skipped the pre-season window for a followed club")
	assert_true(str(result.get("date", "9999")) <= window_end,
		"the stopped run landed beyond the pre-season window")
	var followed := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id IN (" + marks
		+ ") AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff, kickoff_time, id;", ids + [club, club])
	assert_gt(followed.size(), 0, "the followed club lost its friendly")
	assert_eq(str(followed[0]["kickoff"]), str(season.save.current_date()),
		"the run did not stop on the followed friendly date")


func test_a_watched_friendly_settles_through_the_engine() -> void:
	var season := _fresh("watched_friendly")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? AND status <> 'played' "
		+ "ORDER BY kickoff, id LIMIT 1;", [Friendlies.TOUR_AUDI])
	assert_false(fx.is_empty(), "no friendly fixture is available to watch")
	var fixture_id := str(fx["id"])
	var table_before := PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;")
	assert_true(season.set_watch(fixture_id, true), "a friendly fixture refused Watch")
	var watch := season.start_watch(fixture_id)
	assert_eq(str(watch.get("fixture_id", "")), fixture_id, "the friendly watch did not open")
	var engine := MatchEngine.new(TestFriendliesFixture.SEED + 31, str(watch["home"]),
		str(watch["away"]))
	engine.tick()
	var hurt = engine.players[0]
	hurt.injured = true
	engine.requires_winner = true
	engine.extra_time_allowed = false
	engine.score = [1, 1]
	engine.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	engine.shootout_score = [4, 3]
	engine.winner = 0
	engine.phase = "full_time"
	season.record_engine(engine)
	var stored := season.record.fixtures.one(fixture_id)
	assert_eq(str(stored.get("status", "")), "played", "the watched friendly stayed pending")
	assert_eq(int(stored.get("home_goals", 0)), 1, "the watched friendly lost its score")
	assert_eq(int(stored.get("pens_home", -1)), 4, "the watched friendly lost its kicks")
	assert_eq(int(stored.get("pens_away", -1)), 3, "the watched friendly lost its kicks")
	assert_eq(int(stored.get("extra_time", 1)), 0, "a pens-only friendly recorded extra time")
	var injury := PLDatabase.row(
		"SELECT competition_id, kind FROM league_absence WHERE player_id = ?;",
		[str(hurt.key)])
	assert_false(injury.is_empty(), "a watched friendly injury was not written")
	assert_eq(str(injury.get("competition_id", "x")), "",
		"a watched friendly injury was not body-scoped")
	var table_after := PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;")
	assert_eq(str(table_after), str(table_before), "a watched friendly moved the league table")
	var ids := _friendly_ids()
	var marks := ConstraintCommon.marks(ids.size())
	var stats := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id IN ("
		+ marks + ");", ids)
	assert_eq(int(stats.get("n", -1)), 0, "a watched friendly wrote season player stats")


func test_rollover_mints_the_next_preseason_window() -> void:
	var season := _fresh("rollover_friendlies")
	TestSeasonMint.mark_finished(season)
	SeasonSettle.apply(season)
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused the finished season")
	assert_eq(season.save.season_index(), 1, "the rollover did not move to season two")
	var first_league := _first_league_date()
	var first_friendly := _min_friendly_date()
	assert_true(first_friendly != "", "the rolled season minted no friendlies")
	assert_eq(str(season.save.current_date()), first_friendly,
		"the rolled save's clock does not open on the first friendly")
	assert_true(first_friendly < first_league, "rolled friendlies start after matchweek one")
