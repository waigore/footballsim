extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_friendlies_mint")
var CACHE_DIR := TestScratch.dir("cache_friendlies_mint")
const SEED := 1471
const PRISTINE := "_pristine.sqlite"

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_friendlies_pristine", "generated", "fixture_days",
		SEED, ["PL", "LL"], true, [], false)
	assert_not_null(built, "the friendlies pristine was not created: %s" % LeagueSave.last_error)
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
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


func test_boot_mints_the_preseason_window_before_matchweek_one() -> void:
	var season := _fresh("mint_window")
	var first_league := _first_league_date()
	var first_friendly := _min_friendly_date()
	assert_true(first_friendly != "", "the season minted no friendly fixtures")
	assert_eq(str(season.save.current_date()), first_friendly,
		"the clock does not open on the first friendly date")
	assert_true(first_friendly < first_league, "friendlies do not open before matchweek one")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the minted window reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 8, "the scan did not run every predicate")


func test_the_cups_follow_the_borrowed_formats() -> void:
	var season := _fresh("mint_cups")
	var hosted := {}
	for cid in _friendly_ids():
		var rules := Friendlies.rules(str(cid))
		if bool(rules.get("hosted", false)):
			hosted[str(rules.get("country", ""))] = true
	assert_true(hosted.has("England"), "England has no hosted friendly cup")
	assert_true(hosted.has("Spain"), "Spain has no hosted friendly cup")
	var audi := _comp_fixtures(Friendlies.TOUR_AUDI)
	assert_gt(audi.size(), 0, "the Audi Cup has no fixtures")
	var semis := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'SF';",
		[Friendlies.TOUR_AUDI])
	assert_eq(semis.size(), 2, "the Audi Cup lost its two semi-finals")
	var clubs := {}
	for tie in semis:
		clubs[str(tie["home_club_id"])] = true
		clubs[str(tie["away_club_id"])] = true
	assert_eq(clubs.size(), 4, "the Audi Cup holds another number of clubs")
	var emirates := _comp_fixtures(Friendlies.TOUR_EMIRATES)
	assert_eq(emirates.size(), 4, "the Emirates Cup does not hold four fixtures")
	var counts := {}
	for fx in emirates:
		for key in ["home_club_id", "away_club_id"]:
			counts[str(fx[key])] = int(counts.get(str(fx[key]), 0)) + 1
	assert_eq(counts.size(), 4, "the Emirates Cup does not hold four clubs")
	for club in counts:
		assert_eq(int(counts[club]), 2, "an Emirates club does not play two games")
	var icc := _comp_fixtures(Friendlies.TOUR_ICC)
	assert_eq(icc.size(), 12, "the ICC does not hold twelve fixtures")
	var icc_clubs := {}
	var venue_set := {}
	for fx in icc:
		for key in ["home_club_id", "away_club_id"]:
			icc_clubs[str(fx[key])] = int(icc_clubs.get(str(fx[key]), 0)) + 1
		venue_set[str(fx.get("venue", ""))] = true
	assert_eq(icc_clubs.size(), 8, "the ICC does not hold eight clubs")
	for club in icc_clubs:
		assert_eq(int(icc_clubs[club]), 3, "an ICC club does not play three games")
	assert_gte(venue_set.size(), 2, "the ICC did not use multiple neutral venues")


func test_one_off_friendlies_prefer_cross_nation_and_neutral_venues() -> void:
	var season := _fresh("mint_pairing")
	var fixtures := _comp_fixtures(Friendlies.ONE_OFF_ID)
	assert_gt(fixtures.size(), 0, "no one-off friendlies were minted")
	var nation := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		nation[str(row["id"])] = LeagueTiers.country_of(str(row["competition_id"]))
	var cross := false
	for fx in fixtures:
		assert_true(str(fx.get("venue", "")) != "", "a one-off friendly has no neutral venue")
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if str(nation.get(home, "")) != str(nation.get(away, "")):
			cross = true
	assert_true(cross, "no one-off friendly paired across nations")


func test_continue_settles_friendlies_without_competitive_side_effects() -> void:
	var season := _fresh("advance_preseason")
	var first_league := _first_league_date()
	var table_before := PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;")
	var result: Dictionary = LeagueSeasonAdvance.to_date(season, first_league).run_to_end()
	assert_false(bool(result.get("stopped", false)), "the run stopped without a followed club")
	assert_eq(str(season.save.current_date()), first_league,
		"advance to date did not land on matchweek one")
	var ids := _friendly_ids()
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = ids.duplicate()
	binds.append(TieReports.STAGE)
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id IN (" + marks
		+ ") AND status = 'played';", ids).get("n", 0))
	var unplayed := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id IN (" + marks
		+ ") AND status <> 'played';", ids).get("n", 0))
	assert_gt(played, 0, "no friendly fixture settled")
	assert_eq(unplayed, 0, "a friendly fixture was left unplayed")
	var table_after := PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;")
	assert_eq(str(table_after), str(table_before), "friendlies changed the league tables")
	for table in ["league_table", "league_player_stat", "league_discipline"]:
		var rows := PLDatabase.rows(
			"SELECT COUNT(*) AS n FROM " + table + " WHERE competition_id IN ("
			+ marks + ");", ids)
		assert_eq(int((rows[0] as Dictionary).get("n", -1)), 0,
			"friendlies wrote %s rows" % table)
	var absences := PLDatabase.rows(
		"SELECT COUNT(*) AS n FROM league_absence WHERE competition_id IN (" + marks + ");",
		ids)
	assert_eq(int((absences[0] as Dictionary).get("n", -1)), 0,
		"friendlies wrote competition-scoped absence rows")
	var apps := PLDatabase.rows(
		"SELECT COUNT(*) AS n FROM match_event e JOIN league_fixture f "
		+ "ON f.id = e.fixture_id WHERE e.kind = ? AND f.competition_id IN ("
		+ marks + ");", [CupTied.APPEARANCE] + ids)
	assert_eq(int((apps[0] as Dictionary).get("n", -1)), 0,
		"friendlies wrote cup-tied appearance rows")
	var drained := PLDatabase.rows(
		"SELECT COUNT(*) AS n FROM player_condition WHERE condition < 0.99;")
	assert_gt(int((drained[0] as Dictionary).get("n", 0)), 0,
		"friendly minutes did not drain stamina")
	var league_played := PLDatabase.rows(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND status = 'played';")
	assert_eq(int((league_played[0] as Dictionary).get("n", -1)), 0,
		"the run played a league fixture on the landing day")
	assert_true(bool(FriendliesConstraints.scan("friendlies").get("ok", false)),
		"the settled pre-season left the friendlies oracle red")


func test_injuries_carry_and_cards_are_wiped_in_friendlies() -> void:
	var season := _fresh("injury_cards")
	var club := "ENG-ARS1"
	var players := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 3;", [club])
	assert_eq(players.size(), 3, "the club has fewer than three players")
	var hurt := str(players[0]["id"])
	var banned := str(players[1]["id"])
	var sent_off := str(players[2]["id"])
	SeasonAvailability.suspend(banned, club, 2, "red", "2026-07-27", "PL")
	AvailabilityApply.apply_fixture(1, "2026-07-28", [{
		"club_id": club,
		"rows": [{"player_id": sent_off, "yellow": 1, "red": 1}],
		"events": [{"kind": "injury", "player_id": hurt, "club_id": club}],
	}], 11, Friendlies.ONE_OFF_ID, true)
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM league_discipline WHERE competition_id = ? LIMIT 1;",
		[Friendlies.ONE_OFF_ID]).is_empty(), "a friendly wrote a discipline row")
	assert_true(PLDatabase.row(
		"SELECT 1 AS n FROM league_absence WHERE player_id = ? AND kind = 'suspension';",
		[sent_off]).is_empty(), "a friendly red card carried a suspension")
	var served := PLDatabase.row(
		"SELECT matches_left FROM league_absence WHERE player_id = ? AND kind = 'suspension' "
		+ "AND competition_id = 'PL';", [banned])
	assert_eq(int(served.get("matches_left", 0)), 2, "a friendly served a suspension")
	var injury := PLDatabase.row(
		"SELECT competition_id, kind FROM league_absence WHERE player_id = ?;", [hurt])
	assert_false(injury.is_empty(), "a friendly injury was not written")
	assert_eq(str(injury.get("competition_id", "")), "", "a friendly injury was not body-scoped")
	assert_eq(str(injury.get("kind", "")), "injury", "the injury row has another kind")
	assert_true(SeasonAvailability.unavailable(club, "PL").has(hurt),
		"a friendly injury did not carry into the league")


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
		"SELECT * FROM league_fixture WHERE competition_id = ? "
		+ "AND (home_club_id = ? OR away_club_id = ?) ORDER BY kickoff, id LIMIT 1;",
		[Friendlies.TOUR_AUDI, "ENG-ARS1", "ENG-ARS1"])
	if fx.is_empty():
		fx = PLDatabase.row(
			"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY kickoff, id LIMIT 1;",
			[Friendlies.ONE_OFF_ID])
	assert_false(fx.is_empty(), "no friendly fixture is available to watch")
	var fixture_id := str(fx["id"])
	var table_before := PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;")
	assert_true(season.set_watch(fixture_id, true), "a friendly fixture refused Watch")
	var watch := season.start_watch(fixture_id)
	assert_eq(str(watch.get("fixture_id", "")), fixture_id, "the friendly watch did not open")
	var engine := MatchEngine.new(SEED + 31, str(watch["home"]), str(watch["away"]))
	engine.score[0] = 2
	engine.score[1] = 1
	engine.phase = "full_time"
	season.record_engine(engine)
	var stored := season.record.fixtures.one(fixture_id)
	assert_eq(str(stored.get("status", "")), "played", "the watched friendly stayed pending")
	assert_eq(int(stored.get("home_goals", 0)), 2, "the watched friendly lost its score")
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
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the rolled pre-season reported %s" % JSON.stringify(report.get("breaches")))
