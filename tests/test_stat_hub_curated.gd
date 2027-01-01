extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_stat_hub")
var CACHE_DIR := TestScratch.dir("cache_test_stat_hub")
const SEED := 2086
const PRISTINE := "_pristine.sqlite"
const PL := "PL"

var season: LeagueSeasonCore = null
var slug := ""


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonCore.create("Stat Hub Season", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared stat hub season was not created")
	slug = season.save.slug
	_snapshot()


func before_each() -> void:
	season = _fresh()


func after_each() -> void:
	if season != null:
		season.close()
	season = null


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _snapshot() -> void:
	if season == null or season.save == null:
		return
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(SAVE_DIR.path_join(PRISTINE), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


func _fresh() -> LeagueSeasonCore:
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE, season)
	assert_not_null(season, "the pristine stat hub save did not reopen")
	return season


func _clubs(count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT ?;", [PL, count]):
		out.append(str(row["id"]))
	return out


func _pid(club_id: String, keeper: bool, exclude: Array = []) -> String:
	var sql := "SELECT id FROM player WHERE club_id = ? "
	sql += "AND (role = 'GK' OR pos = 'GK')" if keeper \
		else "AND role <> 'GK' AND pos <> 'GK'"
	var binds: Array = [club_id]
	if not exclude.is_empty():
		var marks := PackedStringArray()
		for raw in exclude:
			marks.append("?")
			binds.append(str(raw))
		sql += " AND id NOT IN (%s)" % ",".join(marks)
	sql += " ORDER BY id LIMIT 1;"
	return str(PLDatabase.row(sql, binds).get("id", ""))


func _set_player(pid: String, fields: Dictionary) -> void:
	var sets := PackedStringArray()
	var binds: Array = []
	for key in fields.keys():
		sets.append("%s = ?" % str(key))
		binds.append(fields[key])
	binds.append(pid)
	PLDatabase.execute("UPDATE player SET %s WHERE id = ?;" % ", ".join(sets), binds)


func _stat(pid: String, club: String, comp: String, apps: int, goals: int,
		assists: int, yellow: int, red: int, clean: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[pid, comp, club, season.save.season_index(), apps, goals, assists, yellow,
			red, clean])


func _archive(season_index: int, pid: String, club: String, comp: String, apps: int,
		goals: int, assists: int, yellow: int, red: int, clean: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, "
		+ "player_name, competition_id, club_id, apps, goals, assists, yellow, red, "
		+ "clean_sheets) VALUES (?, ?, '', ?, ?, ?, ?, ?, ?, ?, ?);",
		[season_index, pid, comp, club, apps, goals, assists, yellow, red, clean])


func _fixture(fid: String, home: String, away: String, home_goals: int,
		away_goals: int, kickoff: String, kind: String = "",
		kickoff_time: String = "15:00") -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, home_goals, away_goals, status, "
		+ "result_kind) VALUES (?, ?, 1, ?, ?, ?, ?, ?, ?, 'played', ?);",
		[fid, PL, kickoff, kickoff_time, home, away, home_goals, away_goals, kind])


func _form(pid: String, fid: String, kickoff: String, rating: float) -> void:
	PlayerForm.upsert({"player_id": pid, "fixture_id": fid, "kickoff": kickoff,
		"rating": rating})


func _ledger(club: String, kind: String, amount: int, season_index: int) -> void:
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-20', ?, ?, ?);", [season_index, club, kind, amount])


func _set_table(club: String, stats: Dictionary) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, won, "
		+ "drawn, lost, gf, ga, points, home_played, home_won, home_drawn, home_lost, "
		+ "home_gf, home_ga, away_played, away_won, away_drawn, away_lost, away_gf, "
		+ "away_ga) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[club, PL, int(stats.get("played", 0)), int(stats.get("won", 0)),
			int(stats.get("drawn", 0)), int(stats.get("lost", 0)),
			int(stats.get("gf", 0)), int(stats.get("ga", 0)),
			int(stats.get("points", 0)), int(stats.get("home_played", 0)),
			int(stats.get("home_won", 0)), int(stats.get("home_drawn", 0)),
			int(stats.get("home_lost", 0)), int(stats.get("home_gf", 0)),
			int(stats.get("home_ga", 0)), int(stats.get("away_played", 0)),
			int(stats.get("away_won", 0)), int(stats.get("away_drawn", 0)),
			int(stats.get("away_lost", 0)), int(stats.get("away_gf", 0)),
			int(stats.get("away_ga", 0))])


func _ids(slice: Dictionary) -> Array:
	var out: Array = []
	for raw in slice.get("rows", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _fids(slice: Dictionary) -> Array:
	var out: Array = []
	for raw in slice.get("rows", []):
		out.append(str((raw as Dictionary).get("fixture_id", "")))
	return out


func _assert_slice_shape(slice: Dictionary) -> void:
	for key in ["rows", "total", "page", "page_size", "total_pages", "played_matches"]:
		assert_true(slice.has(key), "slice missing key %s" % key)
	assert_eq(int(slice["page_size"]), 50, "curated slices must use fifty-row pages")
	assert_true(int(slice["page"]) >= 1 and int(slice["page"]) <= int(slice["total_pages"]),
		"slice page is out of range")
	assert_true((slice["rows"] as Array).size() <= 50, "a curated page exceeded fifty rows")


func _seed_full_stats(apps: int = 10) -> void:
	var columns := ["player_id", "competition_id", "club_id", "season_index", "apps"]
	var rows: Array = []
	var season_index := season.save.season_index()
	for row in PLDatabase.rows(
			"SELECT p.id AS id, p.club_id AS club_id FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ?;", [PL]):
		rows.append([str(row["id"]), PL, str(row["club_id"]), season_index, apps])
	PLDatabase.insert_many("league_player_stat", columns, rows)


func test_scope_validation_and_slice_shape() -> void:
	var bad := StatHubTalent.rated("bogus", PL, "", 1)
	assert_eq(int(bad["total"]), 0, "a bogus scope returned rows")
	_assert_slice_shape(bad)
	var missing := StatHubTalent.rated(StatMetrics.LEAGUE, "", "", 1)
	assert_eq(int(missing["total"]), 0, "a league scope without an id returned rows")
	var first := StatHubTalent.rated(StatMetrics.WORLD, "", "", 1)
	_assert_slice_shape(first)
	assert_true(int(first["total"]) > 50, "the world scope should hold more than fifty players")
	assert_eq((first["rows"] as Array).size(), 50, "page one should hold fifty players")
	var second := StatHubTalent.rated(StatMetrics.WORLD, "", "", 2)
	var overlap := _ids(first).filter(func(x: String) -> bool: return _ids(second).has(x))
	assert_eq(overlap.size(), 0, "page turns repeated players")
	var clamped := StatHubTalent.rated(StatMetrics.WORLD, "", "", 999)
	assert_eq(int(clamped["page"]), int(first["total_pages"]), "an out-of-range page did not clamp")
	assert_eq(int(first["total_pages"]),
		int(ceil(float(first["total"]) / 50.0)), "total_pages did not match the slice contract")


func test_day_one_season_views_are_empty() -> void:
	var goals_view := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "goals", 1)
	assert_eq(int(goals_view["total"]), 0, "day one season leaders returned rows")
	assert_eq(int(goals_view["played_matches"]), 0, "day one reported played matches")
	var xi := StatHubBestXI.best_xi(StatMetrics.LEAGUE, PL)
	assert_eq(str(xi["mode"]), "preseason", "day one best XI was not pre-season mode")


func test_season_leaders_rules() -> void:
	var clubs := _clubs(1)
	var club: String = clubs[0]
	var a := _pid(club, false)
	var b := _pid(club, false, [a])
	var c := _pid(club, false, [a, b])
	var d := _pid(club, false, [a, b, c])
	var keeper := _pid(club, true)
	_set_player(a, {"name": "alpha"})
	_set_player(b, {"name": "beta"})
	_set_player(c, {"name": "Gamma"})
	_set_player(d, {"name": "delta"})
	_set_player(keeper, {"name": "Keeper"})
	_stat(a, club, PL, 5, 3, 1, 1, 0, 0)
	_stat(b, club, PL, 4, 3, 0, 0, 0, 0)
	_stat(c, club, PL, 2, 0, 0, 2, 0, 5)
	_stat(d, club, PL, 0, 7, 0, 0, 0, 0)
	_stat(keeper, club, PL, 5, 0, 0, 0, 1, 3)
	_form(a, "f-a", "2026-09-01", 7.0)
	_form(b, "f-b", "2026-09-01", 8.5)
	var goals := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "goals", 1)
	_assert_slice_shape(goals)
	assert_eq(int(goals["total"]), 4, "zero-appearance rows leaked into season goals")
	assert_eq(_ids(goals), [a, b, c, keeper], "season goals tie-break or zero-app filter broke")
	var assists := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "assists", 1)
	assert_eq(_ids(assists)[0], a, "assists leader was wrong")
	var contrib := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "contributions", 1)
	assert_eq(_ids(contrib)[0], a, "goal contributions leader was wrong")
	var clean := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "clean_sheets", 1)
	assert_eq(_ids(clean), [keeper], "clean-sheet leaders must only list keepers")
	assert_eq(int((clean["rows"] as Array)[0]["clean_sheets"]), 3, "keeper clean sheet count wrong")
	var cards := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "cards", 1)
	assert_eq(_ids(cards).slice(0, 3), [c, keeper, a], "discipline tie-break failed")
	var rating := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "rating", 1)
	assert_eq(_ids(rating), [b, a], "form rating board or one-match minimum failed")


func test_career_leaders_include_archive() -> void:
	var clubs := _clubs(1)
	var club: String = clubs[0]
	var outfield := _pid(club, false)
	var keeper := _pid(club, true)
	var other := _pid(club, false, [outfield])
	_stat(outfield, club, PL, 3, 2, 1, 0, 0, 5)
	_archive(9, outfield, club, PL, 10, 4, 3, 0, 0, 2)
	_stat(keeper, club, PL, 4, 0, 0, 0, 0, 2)
	_archive(9, keeper, club, PL, 6, 0, 0, 0, 0, 3)
	_archive(8, other, club, PL, 2, 1, 0, 0, 0, 0)
	var goals := StatHubPlayers.career_leaders(StatMetrics.LEAGUE, PL, "goals", 1)
	assert_eq(_ids(goals), [outfield, other, keeper], "career goals order or archive sum wrong")
	assert_eq(int((goals["rows"] as Array)[0]["goals"]), 6, "career goals did not sum archive")
	var contrib := StatHubPlayers.career_leaders(StatMetrics.LEAGUE, PL, "contributions", 1)
	assert_eq(int((contrib["rows"] as Array)[0]["value"]), 10.0,
		"career goal contributions did not include the archive")
	var apps := StatHubPlayers.career_leaders(StatMetrics.LEAGUE, PL, "apps", 1)
	assert_eq(_ids(apps)[0], outfield, "career apps order was wrong")
	var clean := StatHubPlayers.career_leaders(StatMetrics.LEAGUE, PL, "clean_sheets", 1)
	assert_eq(_ids(clean), [keeper], "career clean sheets must only list keepers")
	assert_eq(int((clean["rows"] as Array)[0]["clean_sheets"]), 5,
		"career clean sheets did not sum archive")


func test_market_queries_and_wage_leader() -> void:
	var clubs := _clubs(1)
	var club: String = clubs[0]
	var star := _pid(club, false)
	PLDatabase.execute(
		"UPDATE player SET ovr = MIN(ovr, 60) WHERE club_id IN (SELECT id FROM club "
		+ "WHERE competition_id = ?) AND id <> ?;", [PL, star])
	_set_player(star, {"ovr": 99, "age": 18})
	PLDatabase.execute(
		"UPDATE player_contract SET wage = 999999 WHERE player_id = ? AND status = 'active';",
		[star])
	var board := StatHubTalent.market(StatMetrics.LEAGUE, PL, "value", 1)
	_assert_slice_shape(board)
	var top: Dictionary = (board["rows"] as Array)[0]
	assert_eq(str(top["id"]), star, "the highest rated player was not the market leader")
	for key in ["age", "position", "ovr", "market_value", "wage", "contract_end"]:
		assert_true(top.has(key), "market row missing %s" % key)
	assert_true(float(top["market_value"]) > 0.0, "market value was zero for a 99 rated player")
	var paid := StatHubTalent.market(StatMetrics.LEAGUE, PL, "wage", 1)
	assert_eq(str((paid["rows"] as Array)[0]["id"]), star, "highest paid player was wrong")
	assert_eq(float((paid["rows"] as Array)[0]["wage"]), 999999.0, "wage value wrong")
	var active := int(PLDatabase.row(
		"SELECT COUNT(DISTINCT player_id) AS n FROM player_contract WHERE status = 'active';"
		).get("n", 0))
	assert_true(int(paid["total"]) <= active, "highest paid listed a player without a contract")


func test_talent_boards_and_potential_leak() -> void:
	var clubs := _clubs(1)
	var club: String = clubs[0]
	var kid := _pid(club, false)
	var older := _pid(club, false, [kid])
	_set_player(kid, {"age": 20, "ovr": 99, "name": "Young Star"})
	_set_player(older, {"age": 22, "ovr": 99, "name": "Old Star"})
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
		+ "curve_seed, base_ovr) VALUES (?, 60, 30.0, 1, 70);", [kid])
	var young := StatHubTalent.youngsters(StatMetrics.LEAGUE, PL, 1)
	_assert_slice_shape(young)
	var young_ids := _ids(young)
	assert_eq(young_ids[0], kid, "the best youngster was not ranked first")
	assert_false(young_ids.has(older), "a 22-year-old leaked into the U21 board")
	for raw in young["rows"]:
		var row: Dictionary = raw
		for forbidden in ["potential", "ceiling", "peak_age", "peak"]:
			assert_false(row.has(forbidden), "wonderkid row leaked %s" % forbidden)
	var before := _ids(young)
	PLDatabase.execute("UPDATE player_development SET potential = 99, peak_age = 18.0;")
	var after := _ids(StatHubTalent.youngsters(StatMetrics.LEAGUE, PL, 1))
	assert_eq(before, after, "potential perturbation changed the wonderkid board")
	var gk1 := _pid(club, true)
	var gk2 := _pid(club, true, [gk1])
	PLDatabase.execute(
		"UPDATE player SET ovr = 50 WHERE id IN (SELECT id FROM player WHERE club_id IN "
		+ "(SELECT id FROM club WHERE competition_id = ?) AND (role = 'GK' OR pos = 'GK')) "
		+ "AND id <> ? AND id <> ?;", [PL, gk1, gk2])
	_set_player(gk1, {"ovr": 80})
	_set_player(gk2, {"ovr": 80})
	_form(gk2, "gk-form", "2026-09-02", 8.0)
	var keepers := StatHubTalent.rated(StatMetrics.LEAGUE, PL, "GK", 1)
	assert_eq(_ids(keepers)[0], gk2, "position board did not rank form above equal ovr")
	for raw in keepers["rows"]:
		assert_eq(str((raw as Dictionary)["position_group"]), "GK",
			"position board leaked another family")
	assert_true(StatHubTalent.rated(StatMetrics.LEAGUE, PL, "NOPE", 1).is_empty()
		or int(StatHubTalent.rated(StatMetrics.LEAGUE, PL, "NOPE", 1)["total"]) == 0,
		"an unknown position family returned rows")


func test_risers_and_fallers() -> void:
	var clubs := _clubs(1)
	var club: String = clubs[0]
	var riser := _pid(club, false)
	var faller := _pid(club, false, [riser])
	var month := StatCohortExtraValues.season_start_month()
	assert_true(month.length() == 7, "the season start month was unavailable")
	for raw in [[riser, 70, 76], [faller, 80, 75]]:
		var pid := str(raw[0])
		var base := int(raw[1])
		var current := int(raw[2])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
			+ "curve_seed, base_ovr) VALUES (?, 90, 27.0, 1, ?);", [pid, base])
		PLDatabase.execute("DELETE FROM player_development_history WHERE player_id = ?;", [pid])
		PLDatabase.execute(
			"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
			+ "VALUES (?, ?, 25.0, ?);", [pid, month, base])
		_set_player(pid, {"ovr": current})
	var risers := StatHubTalent.risers(StatMetrics.LEAGUE, PL, 1)
	assert_eq(_ids(risers)[0], riser, "the biggest riser was not ranked first")
	assert_eq(float((risers["rows"] as Array)[0]["ovr_change"]), 6.0, "riser change wrong")
	var fallers := StatHubTalent.fallers(StatMetrics.LEAGUE, PL, 1)
	assert_eq(_ids(fallers)[0], faller, "the biggest faller was not ranked first")
	assert_eq(float((fallers["rows"] as Array)[0]["ovr_change"]), -5.0, "faller change wrong")


func test_club_table_form_attack_splits_streaks() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	var c2: String = clubs[2]
	var c3: String = clubs[3]
	_fixture("sf1", c0, c1, 2, 0, "2026-09-01")
	_fixture("sf2", c1, c2, 1, 0, "2026-09-02")
	_fixture("sf3", c0, c2, 0, 0, "2026-09-03")
	_fixture("sf4", c0, c1, 3, 1, "2026-09-04")
	_fixture("sf5", c3, c0, 0, 1, "2026-09-05")
	_fixture("sf6", c0, c3, 9, 0, "2026-09-06", "void")
	_fixture("sf7", c0, c1, 0, 0, "2026-09-07", "forfeit")
	_set_table(c0, {"played": 5, "won": 4, "drawn": 1, "lost": 0, "gf": 6, "ga": 1,
		"points": 13, "home_played": 3, "home_won": 2, "home_drawn": 1, "home_lost": 0,
		"home_gf": 5, "home_ga": 1, "away_played": 2, "away_won": 2, "away_drawn": 0,
		"away_lost": 0, "away_gf": 1, "away_ga": 0})
	_set_table(c1, {"played": 4, "won": 1, "drawn": 0, "lost": 3, "gf": 2, "ga": 6,
		"points": 3})
	_set_table(c2, {"played": 2, "won": 0, "drawn": 1, "lost": 1, "gf": 0, "ga": 1,
		"points": 1})
	_set_table(c3, {"played": 0})
	var table_view := StatHubClubs.table(StatMetrics.LEAGUE, PL, 1, "table")
	_assert_slice_shape(table_view)
	var rows: Array = table_view["rows"]
	assert_eq(str((rows[0] as Dictionary)["id"]), c0, "league table did not sort by position")
	assert_eq(int((rows[0] as Dictionary)["position"]), 1, "the top club was not first")
	assert_eq(float((rows[0] as Dictionary)["ppg"]), 2.6, "ppg was wrong")
	assert_eq(int((rows[0] as Dictionary)["clean_sheets"]), 3, "club clean sheets wrong")
	assert_eq((rows[0] as Dictionary)["form"], ["W", "D", "W", "W"],
		"form pips were not oldest to newest")
	assert_eq(int((rows[0] as Dictionary)["form_points"]), 10, "last-five form points wrong")
	var form_view := StatHubClubs.table(StatMetrics.LEAGUE, PL, 1, "form")
	assert_eq(str((form_view["rows"] as Array)[0]["id"]), c0, "form mode leader was wrong")
	var wider := StatHubClubs.table(StatMetrics.COUNTRY, "ENG", 1, "table")
	var wide_ids := _ids(wider)
	assert_eq(wide_ids.slice(0, 3), [c0, c1, c2], "wider scope did not sort by points per game")
	assert_eq(float((wider["rows"] as Array)[0]["value"]), 2.6, "wider table value was not ppg")
	var gf := StatHubClubs.attack_defense(StatMetrics.LEAGUE, PL, "goals_for", 1)
	assert_eq(str((gf["rows"] as Array)[0]["id"]), c0, "goals for leader wrong")
	assert_eq(int(gf["total"]), _clubs(50).size(), "goals for should include zero-played clubs")
	var ga := StatHubClubs.attack_defense(StatMetrics.LEAGUE, PL, "goals_against", 1)
	assert_eq(int(ga["total"]), 3, "goals against did not exclude zero-played clubs")
	assert_eq(str((ga["rows"] as Array)[0]["id"]), c0, "goals against order wrong")
	var ga_rate := StatHubClubs.attack_defense(StatMetrics.LEAGUE, PL,
		"goals_against_per_match", 1)
	assert_eq(str((ga_rate["rows"] as Array)[0]["id"]), c0, "goals against rate order wrong")
	var cs := StatHubClubs.attack_defense(StatMetrics.LEAGUE, PL, "clean_sheets", 1)
	assert_eq(str((cs["rows"] as Array)[0]["id"]), c0, "clean sheet defense leader wrong")
	assert_eq(int((cs["rows"] as Array)[0]["clean_sheets"]), 3, "defense clean sheet value wrong")
	var splits := StatHubClubs.splits(StatMetrics.LEAGUE, PL, "home", 1)
	var split_row: Dictionary = (splits["rows"] as Array)[0]
	assert_eq(str(split_row["id"]), c0, "home splits leader wrong")
	assert_eq(int((split_row["home"] as Dictionary)["points"]), 7, "home points wrong")
	assert_eq(int((split_row["away"] as Dictionary)["points"]), 6, "away points wrong")
	assert_eq(int((split_row["away"] as Dictionary)["gd"]), 1, "away gd wrong")
	var away := StatHubClubs.splits(StatMetrics.LEAGUE, PL, "away", 1)
	assert_eq(str((away["rows"] as Array)[0]["id"]), c0, "away splits leader wrong")
	var current_wins := StatHubClubs.streaks(StatMetrics.LEAGUE, PL, "current_win", 1)
	assert_eq(int((current_wins["rows"] as Array)[0]["value"]), 2.0, "current win streak wrong")
	assert_eq(str((current_wins["rows"] as Array)[0]["id"]), c0, "win streak leader wrong")
	var unbeaten := StatHubClubs.streaks(StatMetrics.LEAGUE, PL, "current_unbeaten", 1)
	assert_eq(int((unbeaten["rows"] as Array)[0]["value"]), 4.0, "unbeaten streak wrong")
	var longest_cs := StatHubClubs.streaks(StatMetrics.LEAGUE, PL, "longest_clean_sheet", 1)
	assert_eq(int((longest_cs["rows"] as Array)[0]["value"]), 2.0,
		"longest clean-sheet streak wrong")


func test_club_finances_wage_vs_position_and_rankings() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	var c2: String = clubs[2]
	var c3: String = clubs[3]
	var season_index := season.save.season_index()
	_ledger(c0, "fee", -1000000, season_index)
	_ledger(c0, "fee", 400000, season_index)
	_ledger(c0, "gate", -555555, season_index)
	_ledger(c0, "fee", -777, season_index - 1)
	_ledger(c1, "fee", 1200000, season_index)
	var by_spend := StatHubClubs.finances(StatMetrics.LEAGUE, PL, "transfer_spend", 1)
	var spend_row: Dictionary = (by_spend["rows"] as Array)[0]
	assert_eq(str(spend_row["id"]), c0, "transfer spend leader wrong")
	assert_eq(float(spend_row["transfer_spend"]), 1000000.0, "spend sum wrong")
	assert_eq(float(spend_row["transfer_income"]), 400000.0, "income sum wrong")
	assert_eq(float(spend_row["net_spend"]), 600000.0, "net spend wrong")
	assert_true(float(spend_row["cash"]) != 0.0 or spend_row.has("cash"), "cash missing")
	for key in ["cash", "wage_bill", "wage_budget", "ffp_headroom", "reputation"]:
		assert_true(spend_row.has(key), "finance row missing %s" % key)
	var by_income := StatHubClubs.finances(StatMetrics.LEAGUE, PL, "transfer_income", 1)
	assert_eq(str((by_income["rows"] as Array)[0]["id"]), c1, "transfer income leader wrong")
	var by_net := StatHubClubs.finances(StatMetrics.LEAGUE, PL, "net_spend", 1)
	assert_eq(str((by_net["rows"] as Array)[0]["id"]), c0, "net spend leader wrong")
	assert_eq(float((by_net["rows"] as Array)[0]["net_spend"]), 600000.0,
		"net spend value wrong")
	var all_clubs := _clubs(50)
	for i in range(all_clubs.size()):
		_set_table(str(all_clubs[i]), {"played": 5, "points": (all_clubs.size() - i) * 3})
	var star := _pid(c0, false)
	PLDatabase.execute(
		"UPDATE player_contract SET wage = 999999 WHERE player_id = ? AND status = 'active';",
		[star])
	var star1 := _pid(c1, false)
	PLDatabase.execute(
		"UPDATE player_contract SET wage = 500000 WHERE player_id = ? AND status = 'active';",
		[star1])
	_set_table(c3, {"played": 0})
	var wage_pos := StatHubClubs.wage_vs_position(StatMetrics.LEAGUE, PL, 1)
	_assert_slice_shape(wage_pos)
	assert_eq(int(wage_pos["total"]), all_clubs.size() - 1, "zero-played clubs were not excluded")
	var bills := StatCohortReads.club_wage_bill()
	var tables := StatCohortReads.season_table()
	var expected := {}
	for raw in all_clubs:
		var cid := str(raw)
		if int(float((tables.get(cid, {}) as Dictionary).get("played", 0))) <= 0:
			continue
		var better := 0
		for other in all_clubs:
			if float(bills.get(str(other), 0.0)) > float(bills.get(cid, 0.0)):
				better += 1
		var position := int(float((tables[cid] as Dictionary).get("position", 0)))
		expected[cid] = float(better + 1 - position)
	for raw in wage_pos["rows"]:
		var row: Dictionary = raw
		assert_eq(float(row["delta"]), float(expected[str(row["id"])]),
			"wage-vs-position delta wrong for %s" % str(row["id"]))
		assert_false(str(row["id"]) == c3, "a zero-played club leaked into wage-vs-position")
	var c0_row := {}
	for raw in wage_pos["rows"]:
		if str((raw as Dictionary)["id"]) == c0:
			c0_row = raw
	assert_false(c0_row.is_empty(), "the top spender missing from wage-vs-position")
	assert_eq(float(c0_row["delta"]), 1.0 - float(c0_row["table_position"]),
		"wage rank did not use count-better plus one")
	var uefa_clubs := _clubs(2)
	var target: String = uefa_clubs[0]
	var runner: String = uefa_clubs[1]
	season.save.put_meta("uefa", "on")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_club_coefficient (season_index, club_id, association, "
		+ "total) VALUES (?, ?, 'ENG', 30);", [season_index, target])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_club_coefficient (season_index, club_id, association, "
		+ "total) VALUES (?, ?, 'ENG', 10);", [season_index, runner])
	var region := str((StatCohortReads.eligible_clubs()[target] as Dictionary)["continent"])
	var ranking := StatHubClubs.rankings(StatMetrics.CONTINENT, region, "uefa_five_year", 1)
	_assert_slice_shape(ranking)
	var ranked := _ids(ranking)
	assert_true(ranked.find(target) >= 0, "the coefficient leader missing from rankings")
	assert_true(ranked.find(target) < ranked.find(runner),
		"rankings did not put the higher coefficient first")
	var row0: Dictionary = (ranking["rows"] as Array)[ranked.find(target)]
	assert_true(row0.has("name") and row0.has("abbr"), "ranking row missing club identity")


func test_match_records_filter_and_order() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	var c2: String = clubs[2]
	var c3: String = clubs[3]
	_fixture("rf1", c0, c1, 5, 0, "2026-09-01")
	_fixture("rf2", c0, c2, 4, 1, "2026-09-02")
	_fixture("rf3", c1, c2, 3, 3, "2026-09-03")
	_fixture("rf4", c2, c3, 2, 1, "2026-09-04")
	_fixture("rf5", c0, c1, 0, 0, "2026-09-05")
	_fixture("rf6", c0, c3, 9, 0, "2026-09-06", "void")
	_fixture("rf7", c1, c3, 6, 0, "2026-09-07", "forfeit")
	_fixture("rf9", c1, c2, 5, 0, "2026-09-09")
	_fixture("rf10", c0, c2, 1, 0, "2026-09-10")
	_fixture("rf11", c0, c1, 2, 1, "2026-09-11")
	var wins := StatHubRecords.biggest_wins(StatMetrics.LEAGUE, PL, 1)
	_assert_slice_shape(wins)
	var win_ids := _fids(wins)
	assert_false(win_ids.has("rf5"), "a draw leaked into biggest wins")
	assert_false(win_ids.has("rf6"), "a double-abandoned match leaked into records")
	assert_eq(win_ids.slice(0, 2), ["rf7", "rf9"], "biggest wins margin or kickoff order wrong")
	assert_true(win_ids.find("rf9") < win_ids.find("rf1"),
		"latest kickoff did not break the margin tie")
	var scoring := StatHubRecords.highest_scoring(StatMetrics.LEAGUE, PL, 1)
	var score_ids := _fids(scoring)
	assert_eq(score_ids[0], "rf3", "highest scoring match was wrong")
	assert_eq(score_ids[1], "rf7", "forfeit match should be included but closer margin first")
	assert_true(score_ids.find("rf2") < score_ids.find("rf9"),
		"closer margin did not break the total-goals tie")
	var win_streaks := StatHubRecords.longest_streaks(StatMetrics.LEAGUE, PL, "win", 1)
	var c0_win := -1
	for raw in win_streaks["rows"]:
		var row: Dictionary = raw
		assert_true(int(row["streak"]) >= 2, "a streak record below two leaked in")
		if str(row["id"]) == c0:
			c0_win = int(row["streak"])
	assert_eq(c0_win, 2, "c0 longest win streak wrong")
	assert_eq(_ids(win_streaks)[0], c0, "longest win streak leader wrong")
	var unbeaten := StatHubRecords.longest_streaks(StatMetrics.LEAGUE, PL, "unbeaten", 1)
	var c0_unbeaten := 0
	for raw in unbeaten["rows"]:
		if str((raw as Dictionary)["id"]) == c0:
			c0_unbeaten = int((raw as Dictionary)["streak"])
	assert_eq(c0_unbeaten, 5, "c0 longest unbeaten run wrong")


func test_best_xi_preseason_and_season() -> void:
	var clubs := _clubs(1)
	var club: String = clubs[0]
	var gk_star := _pid(club, true)
	_set_player(gk_star, {"ovr": 99})
	var pre := StatHubBestXI.best_xi(StatMetrics.LEAGUE, PL)
	assert_eq(str(pre["mode"]), "preseason", "a fresh save was not pre-season mode")
	var rows: Array = pre["rows"]
	assert_true(rows.size() <= 11, "best XI had more than eleven rows")
	var seen := {}
	var slot_families := {}
	for raw in rows:
		var row: Dictionary = raw
		var pid := str(row["id"])
		assert_false(seen.has(pid), "best XI repeated a player")
		seen[pid] = true
		slot_families[str(row["slot_family"])] = int(slot_families.get(
			str(row["slot_family"]), 0)) + 1
		for forbidden in ["potential", "ceiling", "peak_age"]:
			assert_false(row.has(forbidden), "best XI row leaked %s" % forbidden)
	assert_true(slot_families.get("GK", 0) <= 1, "best XI used more than one keeper slot")
	assert_eq(str((rows[0] as Dictionary)["id"]), gk_star, "the top keeper was not picked")
	_fixture("bx1", club, _clubs(2)[1], 1, 0, "2026-09-01")
	_seed_full_stats(10)
	_set_player(gk_star, {"ovr": 99})
	PLDatabase.execute(
		"UPDATE league_player_stat SET clean_sheets = 5, apps = 20 WHERE player_id = ?;",
		[gk_star])
	var st_a := ""
	var st_b := ""
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND pos = 'ST' ORDER BY id LIMIT 2;",
			[club]):
		if st_a == "":
			st_a = str(row["id"])
		else:
			st_b = str(row["id"])
	assert_true(st_a != "" and st_b != "", "the club needs two strikers")
	_set_player(st_a, {"ovr": 70})
	_set_player(st_b, {"ovr": 98})
	_form(st_a, "st-a", "2026-09-01", 9.5)
	_form(st_b, "st-b", "2026-09-01", 5.0)
	var xi := StatHubBestXI.best_xi(StatMetrics.LEAGUE, PL)
	assert_eq(str(xi["mode"]), "season", "a played fixture did not switch best XI to season mode")
	var season_rows: Array = xi["rows"]
	var picked_st := ""
	var season_ids := {}
	for raw in season_rows:
		var row: Dictionary = raw
		assert_false(season_ids.has(str(row["id"])), "season best XI repeated a player")
		season_ids[str(row["id"])] = true
		if str(row["position_group"]) == "ST":
			picked_st = str(row["id"])
	assert_eq(picked_st, st_a, "season best XI did not prefer the higher match rating")
	assert_eq(str((season_rows[0] as Dictionary)["id"]), gk_star,
		"season best XI keeper did not use clean sheets")


func test_best_xi_fills_paired_families_before_empty() -> void:
	var pivots := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE club_id IN (SELECT id FROM club WHERE "
		+ "competition_id = ?) AND pos IN ('RDM','LDM','CDM','CM');", [PL]).get("n", 0))
	assert_true(pivots > 0, "the save should start with pivot players")
	PLDatabase.execute(
		"DELETE FROM player WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?) "
		+ "AND pos IN ('RDM','LDM','CDM','CM');", [PL])
	var xi := StatHubBestXI.best_xi(StatMetrics.LEAGUE, PL)
	var rows: Array = xi["rows"]
	var pivot_rows := 0
	for raw in rows:
		var row: Dictionary = raw
		if str(row["slot_family"]) == "PIVOT":
			pivot_rows += 1
			assert_eq(str(row["position_group"]), "CAM",
				"an open pivot slot was not filled from the paired family")
	assert_true(pivot_rows > 0, "the formation lost its pivot slots")
	assert_true(rows.size() <= 11, "fallback overflowed eleven slots")
	var seen := {}
	for raw in rows:
		var pid := str((raw as Dictionary)["id"])
		assert_false(seen.has(pid), "pair fallback repeated a player")
		seen[pid] = true


func test_overview_preseason_season_and_cache() -> void:
	season.save.ensure_open()
	StatHubStore.shared().invalidate()
	PLDatabase.query_count = 0
	var pre := StatHubOverview.overview(StatMetrics.LEAGUE, PL)
	assert_eq(str(pre["mode"]), "preseason", "a fresh save overview was not pre-season")
	assert_eq((pre["cards"] as Array).size(), 6, "pre-season overview should hold six cards")
	var pre_ids: Array = []
	for raw in pre["cards"]:
		var card: Dictionary = raw
		pre_ids.append(str(card["id"]))
		assert_true((card["rows"] as Array).size() <= 5, "a card showed more than five rows")
	assert_eq(pre_ids, ["top_rated", "most_valuable", "best_youngsters", "richest_clubs",
		"highest_wage_bills", "best_xi"], "pre-season card order or swap was wrong")
	var cold := PLDatabase.query_count
	assert_true(cold > 0 and cold <= 142, "overview cold open exceeded the query ceiling")
	var queries := PLDatabase.query_count
	var again := StatHubOverview.overview(StatMetrics.LEAGUE, PL)
	assert_eq(PLDatabase.query_count, queries, "a cached overview ran SQL again")
	assert_eq(again["cards"], pre["cards"], "the cached overview changed")
	var page_one := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "goals", 1)
	var after_first := PLDatabase.query_count
	var page_two := StatHubPlayers.season_leaders(StatMetrics.LEAGUE, PL, "goals", 2)
	assert_eq(PLDatabase.query_count, after_first, "a page turn ran SQL again")
	assert_eq(int(page_one["page"]), 1, "page one reported the wrong page")
	assert_eq(int(page_two["page"]), 1, "an empty view should stay on page one")
	_ledger(_clubs(1)[0], "fee", -500000, season.save.season_index())
	var spend_pre := StatHubOverview.overview(StatMetrics.LEAGUE, PL)
	var transfer_card := {}
	for raw in spend_pre["cards"]:
		if str((raw as Dictionary)["id"]) == "transfer_spend":
			transfer_card = raw
	assert_false(transfer_card.is_empty(), "pre-season transfer spend card did not appear")
	assert_eq(str(transfer_card["title"]), "TRANSFER SPEND",
		"pre-season transfer card title wrong")


func test_overview_season_cards_and_fallbacks() -> void:
	var clubs := _clubs(2)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_fixture("ov1", c0, c1, 3, 0, "2026-09-01")
	_fixture("ov2", c0, c1, 2, 1, "2026-09-02")
	var scorer := _pid(c0, false)
	_seed_full_stats(2)
	_stat(scorer, c0, PL, 2, 3, 1, 0, 0, 0)
	_form(scorer, "ov-f", "2026-09-01", 8.0)
	_ledger(c0, "fee", -700000, season.save.season_index())
	var snapshot := StatHubOverview.overview(StatMetrics.LEAGUE, PL)
	assert_eq(str(snapshot["mode"]), "season", "played matches did not switch overview to season")
	assert_eq((snapshot["cards"] as Array).size(), 6, "season overview should hold six cards")
	var titles: Array = []
	for raw in snapshot["cards"]:
		titles.append(str((raw as Dictionary)["title"]))
	assert_eq(titles, ["TOP SCORERS", "IN-FORM CLUBS", "TRANSFER SPEND",
		"BEST YOUNGSTERS (U21)", "SEASON BEST XI", "SEASON RECORDS & STREAKS"],
		"season card titles wrong")
	var records: Dictionary = (snapshot["cards"] as Array)[5]
	var kinds: Array = []
	for raw in records["rows"]:
		kinds.append(str((raw as Dictionary)["kind"]))
	assert_true(kinds.has("biggest_win"), "season records missed the biggest win")
	assert_true(kinds.has("longest_win_streak"), "season records missed the win streak")
	var transfer: Dictionary = (snapshot["cards"] as Array)[2]
	assert_eq(str((transfer["rows"] as Array)[0]["id"]), c0, "transfer card leader wrong")


func test_overview_falls_back_to_career_top_scorers() -> void:
	var clubs := _clubs(2)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_fixture("fb1", c0, c1, 0, 0, "2026-09-01")
	var veteran := _pid(c0, false)
	_archive(5, veteran, c0, PL, 30, 12, 3, 0, 0, 0)
	var snapshot := StatHubOverview.overview(StatMetrics.LEAGUE, PL)
	assert_eq(str(snapshot["mode"]), "season", "a played draw did not switch to season mode")
	var records: Dictionary = (snapshot["cards"] as Array)[5]
	assert_eq(str(records["title"]), "CAREER TOP SCORERS",
		"records card did not fall back to career scorers")
	assert_eq(str((records["rows"] as Array)[0]["id"]), veteran,
		"career fallback did not show the top career scorer")
	var transfer: Dictionary = (snapshot["cards"] as Array)[2]
	assert_eq(str(transfer["title"]), "MOST VALUABLE PLAYERS",
		"a season with no spend did not swap the transfer card")
