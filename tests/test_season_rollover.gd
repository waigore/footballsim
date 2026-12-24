extends GdToolsTest


const FIRST_LABEL := "2026-27"
const SECOND_LABEL := "2027-28"
const SEED := TestRolloverFixtures.SEED

var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_440"),
	TestScratch.dir("cache_season_rollover_440"))


func before_all() -> void:
	FX.setup()


func after_all() -> void:
	FX.teardown()


func _open(name: String):
	return FX.open(name)


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false):
	return FX.finished(name, cups, comps, uefa)


func _track(season):
	return FX.track(season)


func _mark_finished(season) -> void:
	FX.mark_finished(season)


func _labels(season) -> Array:
	return TestRolloverFixtures.labels(season)


func _sorted(values: Array) -> Array:
	return TestRolloverFixtures.sorted_copy(values)


func _cup_members(competition_id: String, role: String = "") -> Array:
	return TestRolloverFixtures.cup_members(competition_id, role)


func test_a_new_save_lands_on_the_first_season() -> void:
	var season = _track(TestRolloverFixtures.create(
		"Season One", "generated", "fixture_days", SEED))
	assert_not_null(season, "the save was not created")
	assert_true(season.save.theme_ready(), "a new save is not a market save")
	assert_eq(season.save.season_index(), 0, "a new save did not open on season one")
	assert_eq(season.save.season_label(), FIRST_LABEL, "a new save lost the shipped label")
	assert_eq(int(str(season.save.meta.get("db_version", "0"))), LeagueSave.SCHEMA_VERSION,
		"a new save did not stamp the schema version")


func test_every_market_table_carries_a_season_index() -> void:
	var season = _open("Season Schema")
	assert_not_null(season, "the save was not created")
	for table in ["league_fixture", "league_table", "league_player_stat", "cup_round", "cup_tie",
			"season_archive", "player_season_archive", "player_history", "player_contract",
			"club_finance", "club_ledger"]:
		var columns := {}
		for row in PLDatabase.rows("PRAGMA table_info(%s);" % table):
			columns[str(row["name"])] = true
		assert_true(columns.has("season_index"), "%s has no season_index" % table)
	var row := PLDatabase.row(
		"SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'league_player_stat';")
	assert_true("PRIMARY KEY (player_id, competition_id, club_id)" in str(row.get("sql", "")),
		"a player line is still keyed by the player alone")


func test_building_the_summary_mutates_no_row() -> void:
	var season = _finished("Read Purity")
	var before := FileAccess.get_md5(season.save.path)
	var preview := LeagueSeasonSummary.build(season)
	assert_false(preview.is_empty(), "a finished season has no podium to build")
	var after := FileAccess.get_md5(season.save.path)
	assert_eq(after, before, "building the summary wrote to the save")
	SeasonSettle.apply(season)
	var settled := FileAccess.get_md5(season.save.path)
	LeagueSeasonSummary.build(season)
	assert_eq(FileAccess.get_md5(season.save.path), settled,
		"reading a settled summary wrote again")


func test_retirement_is_a_priced_chance() -> void:
	assert_eq(SeasonAgeing.chance(34), 0.0, "a 34-year-old can retire")
	assert_almost_eq(SeasonAgeing.chance(35), 0.4, 0.001, "thirty-five starts below the stated rate")
	assert_almost_eq(SeasonAgeing.chance(37), 0.7, 0.001, "the rate does not step by fifteen")
	assert_eq(SeasonAgeing.chance(40), 1.0, "a 40-year-old can stay on")


func test_age_comes_from_the_date_of_birth() -> void:
	var season = _open("Ageing")
	assert_not_null(season, "the ageing save was not created")
	PLDatabase.execute(
		"UPDATE player SET date_of_birth = '2000-01-15', age = 1 WHERE id = ("
		+ "SELECT id FROM player ORDER BY id LIMIT 1);")
	var id := str(PLDatabase.row("SELECT id FROM player ORDER BY id LIMIT 1;")["id"])
	SeasonAgeing.age_everyone("2027-07-01")
	var row := PLDatabase.row("SELECT age FROM player WHERE id = ?;", [id])
	assert_eq(int(row.get("age", 0)), 27, "a birth date of 2000 read as another age")


func test_retire_clubs_prefetches_each_competition_once() -> void:
	var season = _open("Club Ageing")
	assert_not_null(season, "the ageing save was not created")
	var comp := str(PLDatabase.row(
		"SELECT competition_id FROM club ORDER BY id LIMIT 1;").get("competition_id", ""))
	assert_ne(comp, "", "the save has no club competition")
	PLDatabase.execute(
		"UPDATE player SET age = 40, date_of_birth = '' WHERE id = ("
		+ "SELECT id FROM player WHERE club_id IN "
		+ "(SELECT id FROM club WHERE competition_id = ?) ORDER BY id LIMIT 1);", [comp])
	var retired := SeasonAgeing.retire_clubs(season, 1, "2027-07-01", [comp, comp])
	assert_gte(retired, 1, "retire_clubs missed the forty-year-old")


func test_a_real_mode_save_rolls_to_a_generated_calendar() -> void:
	var season = _track(TestRolloverFixtures.create("Real Calendar", "real", "fixture_days", SEED))
	assert_not_null(season, "the real-mode save was not created")
	assert_false(PLDatabase.table_exists("fixture"), "the save kept the seed fixture table")
	var rows := PLDatabase.rows(
		"SELECT id, status FROM league_fixture WHERE competition_id = 'PL' AND stage <> ?;",
		[TieReports.STAGE])
	assert_eq(rows.size(), 380, "season one did not install the real calendar")
	for row in rows:
		assert_true(str(row["id"]).begins_with("real-"), "a real fixture lost its real id")
		assert_eq(str(row["status"]), "pending", "a real fixture arrived played")
	_mark_finished(season)
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the real-mode rollover refused")
	assert_eq(season.save.season_index(), 1, "the save did not move to season two")
	var next := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' AND stage <> ?;",
		[TieReports.STAGE])
	assert_eq(next.size(), 380, "season two did not generate a full calendar")
	for row in next:
		assert_false(str(row["id"]).begins_with("real-"),
			"season two reused a real fixture id")


func test_the_rollover_starts_season_two_on_its_own_calendar() -> void:
	var season = _finished("Season Two")
	var champion := str(season.record.standings.table("PL")[0]["club_id"])
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	assert_eq(season.save.season_index(), 1, "the save did not move to season two")
	assert_eq(season.save.season_label(), SECOND_LABEL, "the label did not follow the index")
	assert_eq(_labels(season), [SECOND_LABEL], "a competition kept season one's label")
	assert_eq(season.save.status(), "in_progress", "season two did not open for business")
	var all_unplayed := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' "
		+ "AND stage <> ?;", [TieReports.STAGE]).get("n", 0))
	var league_unplayed := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND status <> 'played' AND stage <> ?;", [TieReports.STAGE]).get("n", 0))
	assert_eq(season.record.fixtures.unplayed(), all_unplayed,
		"season two is not a full calendar")
	assert_eq(league_unplayed, 380, "season two lost a league calendar")
	assert_true(str(season.save.current_date()) >= "2027-06-01",
		"season two's clock is still in season one")
	assert_eq(season.record.fixtures.played(), 0, "season two opens with played fixtures")
	var archived := SeasonArchive.table(0, "PL")
	assert_eq(archived.size(), 20, "season one's table was not archived")
	assert_eq(str(archived[0]["club_id"]), champion, "the archive lost season one's champion")
	assert_eq(int(archived[0]["position"]), 1, "the archive lost its order")
	assert_true(SeasonArchive.table(0, "").size() >= 20, "the archive holds no club rows")


func test_the_season_end_pays_the_prize_and_the_windows_open() -> void:
	var season = _finished("Season Money")
	var champion := str(season.record.standings.table("PL")[0]["club_id"])
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	var prize := PLDatabase.row(
		"SELECT amount, season_index FROM club_ledger WHERE kind = 'prize' AND club_id = ?;",
		[champion])
	assert_false(prize.is_empty(), "the champion was paid no prize money")
	assert_eq(int(prize.get("season_index", -1)), 0, "the prize was booked against another season")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'prize' AND season_index = 0;").get("n", 0)),
		20, "the rollover did not pay the finished season's prize curve")
	var opening := str(season.save.current_date())
	var summer := MarketWindows.state(opening, "ENG")
	assert_true(bool(summer.get("open", false)), "season two opens outside its summer window")
	assert_eq(str(summer.get("season_label", "")), SECOND_LABEL,
		"the window still belongs to season one")
	assert_eq(str(summer.get("source", "")), "generated", "season two did not draw its own windows")
	var winter := MarketWindows.state("2028-01-15", "ENG")
	assert_true(bool(winter.get("open", false)), "season two has no winter window")
	assert_eq(str(winter.get("season_label", "")), SECOND_LABEL, "the winter sits in another season")
	var balances := PLDatabase.row(
		"SELECT COUNT(*) AS n, MIN(season_index) AS oldest FROM club_finance;")
	assert_eq(int(balances.get("n", 0)), 20, "the rollover left a club without an opening balance")
	assert_eq(int(balances.get("oldest", -1)), 1, "a balance did not roll to the new season")


func test_a_second_season_can_be_played_out() -> void:
	var season = _finished("Third Season")
	var first := SeasonRollover.apply(season)
	assert_true(bool(first.get("ok", false)), "season two did not start")
	_mark_finished(season)
	assert_eq(season.save.status(), "complete", "season two never completed")
	var second := SeasonRollover.apply(season)
	assert_true(bool(second.get("ok", false)), "season three did not start")
	assert_eq(season.save.season_index(), 2, "the save did not reach season three")
	assert_eq(season.save.season_label(), "2028-29", "the third label is wrong")
	assert_eq(SeasonArchive.table(1, "PL").size(), 20, "season two was not archived")
	assert_eq(SeasonArchive.table(2, "PL").size(), 0, "season three was archived before it played")
	assert_eq(int(SeasonArchive.table(1, "PL")[0]["position"]), 1, "season two's archive is unordered")


func test_both_advance_paths_route_through_the_clock() -> void:
	var season = _open("Clock Seam")
	assert_not_null(season, "the clock save was not created")
	var ticks = season.market_ticks
	season.advance()
	assert_gt(season.market_ticks, ticks, "CONTINUE skipped the market tick")
	assert_eq(season.market_date, season.save.current_date(), "the tick lost the clock's date")
	for fx in season.record.fixtures.pending_upto(season.save.current_date()):
		LeagueSeasonSim.fixture(season, fx)
	ticks = season.market_ticks
	var before_tick := str(season.save.current_date())
	season.roll_clock()
	assert_gt(season.market_ticks, ticks, "the silent clock skipped the market tick")
	assert_true(season.market_date > before_tick, "the tick did not follow the clock")


func test_the_clock_helper_returns_the_date_and_trace() -> void:
	var season = _open("Clock Helper")
	assert_not_null(season, "the clock helper save was not created")
	var result := SeasonRolloverClock.advance(season, "", "2027-07-01")
	assert_true(str(result.get("clock", "")) >= "2027-07-01",
		"the clock helper moved the date backward")
	assert_eq(JSON.stringify(result.get("trace", [])),
		JSON.stringify(["clock", "cup_state", "uefa_state", "interest", "market_scan"]),
		"the clock helper dropped or reordered a rollover step")


func test_the_podium_offers_new_season_on_desktop_and_phone() -> void:
	var sheet := LeaguePodiumSheet.new()
	for vp in [Vector2(1600.0, 900.0), Vector2(913.0, 411.0)]:
		var items: Array = sheet.layout(vp, {"summary": {}})
		var found := {}
		for item in items:
			if str(item.get("id", "")) == "season:new":
				found = item
		assert_false(found.is_empty(), "no NEW SEASON door at %s" % vp)
		assert_true(bool(found.get("pinned", false)), "NEW SEASON is not pinned at %s" % vp)
		assert_gte(float((found["rect"] as Rect2).size.x), 96.0,
			"NEW SEASON is too narrow on a thumb at %s" % vp)
		assert_true((found["rect"] as Rect2).position.x > 24.0, "NEW SEASON covers BACK")


func test_the_new_season_door_rolls_over_and_lands_on_the_hub() -> void:
	var season = _finished("Door Season")
	var screen := FakeScreen.new(season)
	LeagueSaveDoors.start_season(screen)
	assert_eq(season.save.season_index(), 1, "the door did not start season two")
	assert_eq(screen.mode, LeagueModes.MODE_HUB, "the door did not land on the hub")
	assert_eq(screen.nav.depth(), 0, "the door left season one's pages behind")
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[TieReports.STAGE]).get("n", 0))
	assert_eq(season.record.fixtures.unplayed(), total,
		"season two has no calendar to show")
	assert_eq(season.record.fixtures.played(), 0, "season two opens with played fixtures")
	var hub := season.state()
	assert_eq(int(hub.get("season_index", -1)), 1, "the hub still reads season one")
	assert_eq(str(hub.get("season_label", "")), SECOND_LABEL, "the hub lost season two's label")
	assert_eq(int(hub.get("total", 0)), total, "the hub does not count season two's fixtures")


func test_an_old_save_refuses_to_open_and_writes_nothing() -> void:
	var season = _finished("Old Save")
	var path = season.save.path
	PLDatabase.execute("DELETE FROM save_meta WHERE key = 'season_index';")
	LeagueSave.close()
	var before := FileAccess.get_md5(path)
	var opened := TestRolloverFixtures.open_slug(season.save.slug)
	assert_true(opened == null, "a save without the market schema opened")
	assert_eq(LeagueSave.last_error, LeagueSave.NEW_SAVE_MESSAGE, "the refusal gave no reason")
	assert_eq(FileAccess.get_md5(path), before, "refusing the save wrote to it")
	assert_eq(PLDatabase.current_path(), "", "a refused save stayed open")


func test_an_unfinished_season_cannot_roll_over() -> void:
	var season = _open("Open Season")
	assert_not_null(season, "the open save was not created")
	var before := FileAccess.get_md5(season.save.path)
	var result := SeasonRollover.apply(season)
	assert_false(bool(result.get("ok", true)), "an unplayed season rolled into the next")
	assert_eq(str(result.get("reason", "")), "season_open", "the refusal named no reason")
	assert_eq(season.save.season_index(), 0, "the refused rollover moved the season")
	assert_eq(FileAccess.get_md5(season.save.path), before, "the refused rollover wrote to the save")


func test_a_null_season_is_refused_and_rolls_nothing() -> void:
	var result := SeasonRollover.apply(null)
	assert_false(bool(result.get("ok", true)), "a null season rolled over")
	assert_eq(str(result.get("reason", "")), "no_season", "the null refusal named no reason")


func test_cups_off_leave_the_seeded_pools_alone() -> void:
	var season = _finished("Cups Off", false, ["PL"], false)
	var before := _sorted(_cup_members("CS", "F"))
	assert_eq(before.size(), 2, "the seed lost the Community Shield priors")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "a cups-off rollover refused a finished season")
	assert_eq(_sorted(_cup_members("CS", "F")), before, "cups off rewrote the Shield priors")
	assert_true(LeagueCupPools.reading(season.save, "CS").is_empty(),
		"cups off still wrote a cup_pools reading")
	assert_true(LeagueCupPools.reading(null, "CS").is_empty(),
		"a null save invented a reading")
	assert_true(LeagueCupPools.rebuild(null, 0, {}, {}).get("ok", true) == false,
		"a null season rebuilt the pools")


func test_simulated_valuation_form_moves_only_after_sim_appearances() -> void:
	var season = _open("Valuation")
	assert_not_null(season, "the valuation save was not created")
	var club_id := "ENG-MUN1"
	var player_id := str(PLRepository.shared().squad(club_id)[0]["id"])
	var before_player := PLRepository.shared().player(player_id)
	assert_true((before_player["season"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world season line")
	assert_true((before_player["career"] as Dictionary).is_empty(),
		"a pre-season player shows a real-world career line")
	var pos := str(before_player["pos"])
	assert_eq(MarketValuation.form_mult(before_player["season"], pos), 1.0,
		"a player with no simulated appearances has a moved form multiplier")
	assert_ne(MarketValuation.form_mult({"apps": 4, "goals": 8, "assists": 4}, pos), 1.0,
		"the form multiplier ignored the apps key")
	var contract := {"end_date": "2027-06-30"}
	var day := "2026-08-15"
	var worth_before := MarketValuation.value(before_player, contract, day)
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 0, 4, 8, 4, 1, 0);",
		[player_id, club_id])
	PLRepository.shared().invalidate()
	var after_player := PLRepository.shared().player(player_id)
	var line: Dictionary = after_player["season"]
	assert_eq(int(line.get("matches", -1)), 4, "the season line lost its matches")
	assert_eq(int(line.get("apps", -1)), 4, "the season line lost its apps")
	assert_eq(int(line.get("goals", -1)), 8, "the season line lost its goals")
	assert_eq(int(line.get("yellow", -1)), 1, "the season line lost its cards")
	assert_eq(str(line.get("season_label", "")), season.save.season_label(),
		"the season line lost its label")
	assert_eq(int((after_player["career"] as Dictionary).get("matches", -1)), 4,
		"the career line lost the live season")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) "
		+ "VALUES (0, ?, 'Archived', 'PL', ?, 2, 1, 0, 0, 0);", [player_id, club_id])
	PLRepository.shared().invalidate()
	var archived := PLRepository.shared().player(player_id)
	assert_eq(int((archived["career"] as Dictionary).get("matches", -1)), 6,
		"the career line did not add the archived season")
	assert_eq(int((archived["season"] as Dictionary).get("matches", -1)), 4,
		"the season line picked up an archived row")
	var worth_after := MarketValuation.value(archived, contract, day)
	assert_gt(worth_after, worth_before, "simulated form did not move the player's value")
	assert_ne(MarketValuation.form_mult(archived["season"], pos), 1.0,
		"simulated form left the multiplier neutral")


func test_bound_repository_doors_never_read_the_snapshot() -> void:
	var season = _open("Bound Doors")
	assert_not_null(season, "the bound save was not created")
	var meta := PLRepository.shared().meta()
	for key in ["season_label", "current_date", "season_index", "name", "seed", "created_at"]:
		assert_true(meta.has(key), "the bound meta door lost %s" % key)
	for key in ["snapshot_date", "source", "ratings_source"]:
		assert_false(meta.has(key), "the bound meta door exposed %s" % key)
	assert_eq(PLRepository.shared().table("PL").size(), 20,
		"the bound table door lost the live league")
	assert_eq(PLRepository.shared().table("LL"), [],
		"the bound table door fell back to table_row")
	assert_eq(PLRepository.shared().leaders(6, "goals", "LL"), [],
		"the bound leaders door fell back to season_stat")
	assert_eq(PLRepository.shared().fixtures("", 8, "LL"), [],
		"the bound fixtures door fell back to fixture")
	assert_eq(PLRepository.shared().upcoming("", 6, "LL"), [],
		"the bound upcoming door fell back to fixture")
	var ll_club := str(PLRepository.shared().club_ids("LL")[0])
	assert_true((PLRepository.shared().club(ll_club)["table"] as Dictionary).is_empty(),
		"the bound club door fell back to table_row")
	var bulk := PLRepository.shared().clubs_by_ids([ll_club])
	assert_true(((bulk[ll_club] as Dictionary)["table"] as Dictionary).is_empty(),
		"the bound bulk club door fell back to table_row")
	assert_true(PositionRace.series(ll_club).is_empty(),
		"the bound position race fell back to fixture")


class FakeScreen extends RefCounted:
	const MODE_HUB := LeagueModes.MODE_HUB
	var season = null
	var mode := LeagueModes.MODE_PODIUM
	var state := LeagueUiState.new()
	var nav := LeagueNavStack.new()
	var pages = null
	var refreshes := 0

	func _init(owner) -> void:
		season = owner
		pages = self

	func refresh() -> void:
		refreshes += 1

	func push_page() -> void:
		pass

	func close() -> void:
		pass

	func show_report(_fixture_id: String) -> void:
		pass

	func show_roundup(_reports: Array) -> void:
		pass

	func open_season(_target, _show_podium: bool = false) -> void:
		pass
