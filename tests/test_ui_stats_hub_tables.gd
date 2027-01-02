extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_stats_hub_tables")
var CACHE_DIR := TestScratch.dir("cache_test_stats_hub_tables")
const SEED := 2088
const PRISTINE := "_pristine.sqlite"
const PL := "PL"
const DESKTOP := Vector2(1600, 900)
const MID := Vector2(800, 900)
const PHONE := Vector2(411, 914)

var season: LeagueSeasonCore = null
var slug := ""
var sheet := LeagueStatsSheet.new()


class FakeScreen:
	extends RefCounted
	signal wiki_return_requested()
	var state := LeagueUiState.new()
	var season: LeagueSeasonCore = null
	var touch := false
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1


func before_all() -> void:
	add_child(sheet.strip)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestWorldCache.open("Stats Hub Tables", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared stats hub tables season was not created")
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
	if is_instance_valid(sheet.strip):
		sheet.strip.queue_free()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _snapshot() -> void:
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
	assert_not_null(season, "the pristine stats hub tables save did not reopen")
	StatHubStore.shared().invalidate()
	return season


func _clubs(count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT ?;", [PL, count]):
		out.append(str(row["id"]))
	return out


func _pid(club_id: String, keeper: bool = false, exclude: Array = []) -> String:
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


func _stat(pid: String, club: String, apps: int, goals: int, assists: int,
		clean: int = 0) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0, ?);",
		[pid, PL, club, season.save.season_index(), apps, goals, assists, clean])


func _seed_full_stats(apps: int = 2) -> void:
	var columns := ["player_id", "competition_id", "club_id", "season_index", "apps"]
	var rows: Array = []
	var season_index := season.save.season_index()
	for row in PLDatabase.rows(
			"SELECT p.id AS id, p.club_id AS club_id FROM player p "
			+ "JOIN club c ON c.id = p.club_id WHERE c.competition_id = ?;", [PL]):
		rows.append([str(row["id"]), PL, str(row["club_id"]), season_index, apps])
	PLDatabase.insert_many("league_player_stat", columns, rows)


func _fixture(fid: String, home: String, away: String, home_goals: int,
		away_goals: int, kickoff: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, home_goals, away_goals, status) "
		+ "VALUES (?, ?, 1, ?, '15:00', ?, ?, ?, ?, 'played');",
		[fid, PL, kickoff, home, away, home_goals, away_goals])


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


func _ledger(club: String, amount: int) -> void:
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-20', ?, 'fee', ?);",
		[season.save.season_index(), club, amount])


func _form(pid: String, fid: String, kickoff: String, rating: float) -> void:
	PlayerForm.upsert({"player_id": pid, "fixture_id": fid, "kickoff": kickoff,
		"rating": rating})


func _player_name(pid: String) -> String:
	return str(PLDatabase.row("SELECT name FROM player WHERE id = ?;", [pid]).get("name", ""))


func _row_ids(view: Dictionary) -> Array:
	var out: Array = []
	for raw in (view["table"] as Dictionary).get("rows", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _last_page_ids(screen: FakeScreen, filters: Dictionary, view: Dictionary) -> Array:
	var table: Dictionary = view["table"]
	(filters["players"] as Dictionary)["page"] = maxi(int(table["total_pages"]) - 1, 0)
	return _row_ids(_view(screen))


func _sort_doors(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		var id := str((raw as Dictionary).get("id", ""))
		if id.begins_with("statscolsort:"):
			out.append(id)
	return out


func _screen(touch: bool = false) -> FakeScreen:
	var screen := FakeScreen.new()
	screen.season = season
	screen.touch = touch
	return screen


func _view(screen: FakeScreen, context: Dictionary = {}) -> Dictionary:
	return LeagueStatsView.build(screen, context)


func _open(vp: Vector2, view: Dictionary) -> Array:
	sheet.strip.size = vp
	return sheet.layout(vp, view)


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw as Dictionary
	return {}


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for raw in items:
		if str((raw as Dictionary).get("kind", "")) == kind:
			out.append(raw)
	return out


func _head_raw_texts(items: Array) -> Array:
	var heads := _of_kind(items, "statstablehead")
	if heads.is_empty():
		return []
	var out: Array = []
	for raw in (heads[0] as Dictionary).get("cells", []):
		out.append(str((raw as Dictionary).get("text", "")))
	return out


func _head_texts(items: Array) -> Array:
	var out: Array = []
	for raw in _head_raw_texts(items):
		var text := str(raw)
		if text.ends_with(" ▼"):
			text = text.substr(0, text.length() - 2)
		elif text.ends_with(" ▲"):
			text = text.substr(0, text.length() - 2)
		out.append(text)
	return out


func _row(items: Array, id: String) -> Dictionary:
	for raw in _of_kind(items, "statstablerow"):
		if str((raw as Dictionary).get("id", "")) == id:
			return raw as Dictionary
	return {}


func _cell_text(item: Dictionary, cell_id: String) -> String:
	var row: Dictionary = item.get("row", {})
	var cells: Dictionary = row.get("cells", {})
	var cell: Variant = cells.get(cell_id, {})
	if cell is Dictionary:
		return str((cell as Dictionary).get("text", ""))
	return ""


func _row_cell_texts(item: Dictionary) -> Array:
	var out: Array = []
	for raw in item.get("cells", []):
		out.append(str((raw as Dictionary).get("text", "")))
	return out


func test_players_day_one_defaults_to_squad_talent_and_manual_choice_sticks() -> void:
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:players")
	var view := _view(screen)
	var table: Dictionary = view["table"]
	assert_eq(str((screen.state.stats_filter["players"] as Dictionary)["category"]),
		"squad_talent", "day one did not land on squad talent")
	assert_false((table["rows"] as Array).is_empty(),
		"the day-one squad and talent table listed no players")
	assert_true(bool(table["player"]), "the players table lost its player flag")
	assert_true(LeagueStatsActions.press(screen, "statscat:season_leaders"),
		"the season leaders category did not apply")
	view = _view(screen)
	table = view["table"]
	assert_eq(str((screen.state.stats_filter["players"] as Dictionary)["category"]),
		"season_leaders", "a manual category choice did not stick")
	assert_true((table["rows"] as Array).is_empty(), "day-one season leaders listed rows")
	assert_eq(str(table["empty_note"]),
		LeagueStatsPlayersModel.DAY_ONE_NOTE, "day-one season leaders lost its note")
	LeagueStatsActions.press(screen, "statscat:form_rating")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["empty_note"]),
		LeagueStatsPlayersModel.DAY_ONE_NOTE, "day-one form rating lost its note")


func test_players_season_leaders_cells_columns_links_and_hold_zones() -> void:
	var clubs := _clubs(2)
	var club: String = clubs[0]
	var scorer := _pid(club)
	_fixture("t1", club, str(clubs[1]), 3, 0, "2026-09-01")
	_seed_full_stats(2)
	_stat(scorer, club, 2, 4, 2)
	StatHubStore.shared().invalidate()
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:players")
	var view := _view(screen)
	var table: Dictionary = view["table"]
	assert_eq(str((screen.state.stats_filter["players"] as Dictionary)["category"]),
		"season_leaders", "played matches did not default to season leaders")
	assert_eq(str((screen.state.stats_filter["players"] as Dictionary)["sub"]), "goals",
		"season leaders did not default to goals")
	var items := _open(DESKTOP, view)
	var head := _head_texts(items)
	for label in ["#", "PLAYER", "POS", "APPS", "G", "A", "G+A"]:
		assert_has(head, label, "the players desktop header lost %s" % label)
	assert_has(_head_raw_texts(items), "G ▼",
		"the default goals sort lost its descending arrow")
	var row := _row(items, EntityLabel.player_door(scorer))
	assert_false(row.is_empty(), "the scorer row is missing")
	var cells: Dictionary = (row["row"] as Dictionary)["cells"]
	assert_eq(str((cells["goals"] as Dictionary)["text"]), "4", "the goals cell was wrong")
	assert_eq(str((cells["assists"] as Dictionary)["text"]), "2", "the assists cell was wrong")
	assert_eq(str((cells["contrib"] as Dictionary)["text"]), "6",
		"the goal contributions cell was wrong")
	assert_false(_item(items, EntityLabel.club_door(club)).is_empty(),
		"a player row lost its nested club door")
	var names: Array = sheet.names.zones
	var held := false
	for raw in names:
		var zone: Dictionary = raw
		if str(zone.get("kind", "")) == "player" and str(zone.get("id", "")) == scorer:
			held = true
	assert_true(held, "the player name registered no hold zone")


func test_players_categories_position_lock_search_and_sort() -> void:
	var clubs := _clubs(2)
	var club: String = clubs[0]
	var star := _pid(club)
	var keeper := _pid(club, true)
	_fixture("t1", club, str(clubs[1]), 1, 0, "2026-09-01")
	_seed_full_stats(2)
	_stat(star, club, 2, 4, 1)
	_stat(keeper, club, 2, 0, 0, 2)
	StatHubStore.shared().invalidate()
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:players")
	LeagueStatsActions.press(screen, "statscat:season_leaders")
	LeagueStatsActions.press(screen, "statssub:clean_sheets")
	var view := _view(screen)
	assert_true(bool(view["hub_gk_only"]), "clean sheets did not lock the position filter")
	assert_eq(str((filters["players"] as Dictionary)["position"]), "GK",
		"clean sheets did not lock to goalkeeper")
	assert_false(LeagueStatsActions.press(screen, "statspos:ST"),
		"a locked goalkeeper filter accepted an outfield position")
	var items := _open(DESKTOP, view)
	var head := _head_texts(items)
	assert_false(head.has("GA ▼") and head.has("G ▼"), "clean sheets kept an attacker header")
	assert_has(head, "CS", "clean sheets lost its CS column")
	assert_has(head, "GA", "clean sheets lost its GA column")
	var keeper_row := _row(items, EntityLabel.player_door(keeper))
	assert_eq(str(((keeper_row["row"] as Dictionary)["cells"] as Dictionary)["clean"]["text"]),
		"2", "the keeper clean sheet cell was wrong")
	LeagueStatsActions.press(screen, "statscat:market_value")
	view = _view(screen)
	var table: Dictionary = view["table"]
	assert_eq(str((filters["players"] as Dictionary)["sub"]), "value",
		"market value did not default to most valuable")
	assert_false((table["rows"] as Array).is_empty(), "most valuable listed no players")
	LeagueStatsActions.press(screen, "statssub:wage")
	view = _view(screen)
	var phone := _open(PHONE, view)
	var wage_rows := _of_kind(phone, "statstablerow")
	assert_false(wage_rows.is_empty(), "the highest paid phone table listed no players")
	var wage_head := _head_texts(phone)
	assert_has(wage_head, "WAGE/WK", "the highest paid phone header lost its wage column")
	LeagueStatsActions.press(screen, "statscat:squad_talent")
	LeagueStatsActions.press(screen, "statssub:rated")
	LeagueStatsActions.press(screen, "statspos:GK")
	view = _view(screen)
	assert_eq(str((filters["players"] as Dictionary)["position"]), "GK",
		"the position filter was not stored")
	var gk_items := _open(DESKTOP, view)
	assert_false(_row(gk_items, EntityLabel.player_door(keeper)).is_empty(),
		"the goalkeeper filter dropped its keeper")
	assert_true(_row(gk_items, EntityLabel.player_door(star)).is_empty(),
		"the goalkeeper filter kept an outfielder")
	filters["query"] = "zzzz-no-such-player"
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["empty_note"]),
		LeagueStatsPlayersModel.EMPTY_NOTE, "an empty player search lost its note")
	filters["query"] = ""
	LeagueStatsActions.press(screen, "statspos:all")
	LeagueStatsActions.press(screen, "statssub:rated")
	var before := _view(screen)
	assert_eq(str((before["table"] as Dictionary)["sort_col"]), "ovr",
		"top rated did not start sorted on overall")
	assert_true(LeagueStatsActions.press(screen, "statscolsort:age"),
		"the age header did not sort")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "age",
		"the active sort column was not age")
	assert_true(bool((view["table"] as Dictionary)["sort_desc"]),
		"the first age sort was not descending")
	LeagueStatsActions.press(screen, "statscolsort:age")
	view = _view(screen)
	assert_false(bool((view["table"] as Dictionary)["sort_desc"]),
		"a second age tap did not flip the direction")


func test_players_responsive_columns_pager_and_page_turns() -> void:
	var clubs := _clubs(2)
	var club: String = clubs[0]
	_fixture("t1", club, str(clubs[1]), 2, 0, "2026-09-01")
	_stat(_pid(club), club, 2, 4, 2)
	StatHubStore.shared().invalidate()
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:players")
	LeagueStatsActions.press(screen, "statscat:season_leaders")
	var view := _view(screen)
	var wide := _head_texts(_open(DESKTOP, view))
	assert_has(wide, "POS", "the desktop header lost its position column")
	var narrow := _head_texts(_open(PHONE, view))
	assert_false(narrow.has("POS"), "the phone header kept its position column")
	var phone_row := _row(_open(PHONE, view), EntityLabel.player_door(_pid(club)))
	assert_true(str(phone_row.get("meta", "")).ends_with("·"),
		"the phone row lost its compact position prefix")
	assert_eq(int((view["table"] as Dictionary)["total_pages"]), 1,
		"one page of players reported extra pages")
	assert_true(_item(_open(DESKTOP, view), "statspage:1").is_empty(),
		"a one-page table drew a pager")
	var leader_rows: Array = []
	var idx := 0
	for row in PLDatabase.rows(
			"SELECT p.id AS id, p.club_id AS club_id FROM player p JOIN club c "
			+ "ON c.id = p.club_id WHERE c.competition_id = ?;", [PL]):
		leader_rows.append([str(row["id"]), PL, str(row["club_id"]),
			season.save.season_index(), 2, 50 + idx, 0, 0, 0, 0])
		idx += 1
	PLDatabase.insert_many("league_player_stat",
		["player_id", "competition_id", "club_id", "season_index", "apps", "goals",
			"assists", "yellow", "red", "clean_sheets"], leader_rows, "IGNORE")
	StatHubStore.shared().invalidate()
	view = _view(screen)
	assert_gte(int((view["table"] as Dictionary)["total_pages"]), 2,
		"a full player cohort did not paginate")
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the player pager did not advance")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 1,
		"the player page did not move")
	view = _view(screen)
	var second := _open(DESKTOP, view)
	assert_false(_item(second, "statspage:-1").is_empty(),
		"the second page lost its PREV button")
	var rows := _of_kind(second, "statstablerow")
	assert_false(rows.is_empty(), "the second page rendered no rows")
	var cells: Dictionary = ((rows[0] as Dictionary)["row"] as Dictionary)["cells"]
	assert_eq(str((cells["rank"] as Dictionary)["text"]), "51",
		"the second page did not renumber its ranks")
	filters["query"] = "zzzz"
	assert_true(LeagueStatsActions.press(screen, "statsquery"),
		"the search route did not reset the page")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 0,
		"typing a search did not reset the player page")


func test_clubs_table_form_pips_caption_and_sort() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_fixture("cf1", c0, c1, 2, 0, "2026-09-01")
	_fixture("cf2", c1, c0, 1, 1, "2026-09-02")
	_set_table(c0, {"played": 2, "won": 1, "drawn": 1, "lost": 0, "gf": 3, "ga": 1,
		"points": 4, "home_played": 1, "home_won": 1, "home_drawn": 0, "home_lost": 0,
		"home_gf": 2, "home_ga": 0, "away_played": 1, "away_won": 0, "away_drawn": 1,
		"away_lost": 0, "away_gf": 1, "away_ga": 1})
	_set_table(c1, {"played": 2, "won": 0, "drawn": 1, "lost": 1, "gf": 1, "ga": 3,
		"points": 1})
	StatHubStore.shared().invalidate()
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:clubs")
	var view := _view(screen)
	var table: Dictionary = view["table"]
	assert_eq(str((filters["clubs"] as Dictionary)["category"]), "table_form",
		"clubs did not default to table and form")
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "table",
		"table and form did not default to the table")
	assert_eq(str(table["head_caption"]), LeagueStatsClubsSpec.CAPTION,
		"the table lost its oldest-first caption")
	assert_eq(str(table["sort_col"]), "", "the league table did not keep official order")
	var items := _open(DESKTOP, view)
	assert_false(_of_kind(items, "caption").is_empty(),
		"the form caption was not laid out")
	var head := _head_texts(items)
	for label in ["#", "CLUB", "P", "W", "D", "L", "GD", "PTS", "PPG", "CS", "FORM"]:
		assert_has(head, label, "the clubs desktop header lost %s" % label)
	var row := _row(items, EntityLabel.club_door(c0))
	assert_false(row.is_empty(), "the league leader row is missing")
	assert_eq(_cell_text(row, "gd"), "+2", "the goal difference was not signed")
	assert_eq(_cell_text(row, "ppg"), "2.00", "points per game was wrong")
	assert_eq(_cell_text(row, "clean"), "1", "club clean sheets were wrong")
	var pips: Array = (row["row"] as Dictionary)["pips"]
	assert_eq(pips, ["W", "D"], "the form pips were not oldest to first")
	var row_cells := _row_cell_texts(row)
	assert_true(row_cells.has("W") and row_cells.has("D"),
		"the form pips were not rendered into row cells")
	var phone := _open(PHONE, view)
	var phone_row := _row(phone, EntityLabel.club_door(c0))
	assert_false(phone_row.is_empty(), "the phone club table lost its leader row")
	var phone_head := _head_texts(phone)
	assert_false(phone_head.has("W"), "the phone header kept the W column")
	assert_has(phone_head, "FORM", "the phone header lost its form column")
	LeagueStatsActions.press(screen, "statssub:form")
	view = _view(screen)
	var form_phone := _head_texts(_open(PHONE, view))
	assert_has(form_phone, "F-PTS", "the form sub-view lost its F-PTS header")
	assert_true(LeagueStatsActions.press(screen, "statscolsort:points"),
		"the points header did not sort")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "points",
		"the points sort did not apply")
	assert_true(bool((view["table"] as Dictionary)["sort_desc"]),
		"the points sort did not start descending")
	var sorted := _row(_open(DESKTOP, view), EntityLabel.club_door(c0))
	assert_eq(_cell_text(sorted, "points"), "4", "the points cell was wrong")


func test_clubs_attack_defense_home_away_and_streaks() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	var c2: String = clubs[2]
	_fixture("cf1", c0, c1, 2, 0, "2026-09-01")
	_fixture("cf2", c0, c2, 1, 0, "2026-09-02")
	_fixture("cf3", c1, c0, 0, 0, "2026-09-03")
	_set_table(c0, {"played": 3, "won": 2, "drawn": 1, "lost": 0, "gf": 3, "ga": 0,
		"points": 7, "home_played": 1, "home_won": 1, "home_drawn": 0, "home_lost": 0,
		"home_gf": 1, "home_ga": 0, "away_played": 2, "away_won": 1, "away_drawn": 1,
		"away_lost": 0, "away_gf": 2, "away_ga": 0})
	_set_table(c1, {"played": 2, "won": 0, "drawn": 1, "lost": 1, "gf": 0, "ga": 2,
		"points": 1})
	_set_table(c2, {"played": 1, "won": 0, "drawn": 0, "lost": 1, "gf": 0, "ga": 1,
		"points": 0})
	StatHubStore.shared().invalidate()
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:clubs")
	LeagueStatsActions.press(screen, "statscat:attack_defense")
	var view := _view(screen)
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "attack",
		"attack and defense did not default to attack")
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "gf",
		"attack did not sort by goals for")
	var attack := _open(DESKTOP, view)
	var head := _head_texts(attack)
	for label in ["GF", "GF/G", "GA", "GA/G", "GD", "CS"]:
		assert_has(head, label, "the attack header lost %s" % label)
	var leader := _row(attack, EntityLabel.club_door(c0))
	assert_eq(_cell_text(leader, "gf_rate"), "1.00", "goals for per match was wrong")
	assert_eq(_cell_text(leader, "ga_rate"), "0.00", "goals against per match was wrong")
	LeagueStatsActions.press(screen, "statssub:defense")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "ga",
		"defense did not sort by goals against")
	assert_false(bool((view["table"] as Dictionary)["sort_desc"]),
		"defense did not start ascending")
	LeagueStatsActions.press(screen, "statscat:home_away")
	view = _view(screen)
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "home",
		"home and away did not default to home")
	var away_head := _head_texts(_open(DESKTOP, view))
	for label in ["P", "W", "D", "L", "GF", "GA", "GD", "PTS"]:
		assert_has(away_head, label, "the home split header lost %s" % label)
	var narrow := _open(PHONE, view)
	var record_row := _row(narrow, EntityLabel.club_door(c0))
	var record_cells := _row_cell_texts(record_row)
	assert_has(record_cells, "1-0-0", "the phone split lost its W-D-L record")
	LeagueStatsActions.press(screen, "statssub:away")
	view = _view(screen)
	var away_row := _row(_open(DESKTOP, view), EntityLabel.club_door(c0))
	assert_eq(_cell_text(away_row, "points"), "4", "the away split points were wrong")
	LeagueStatsActions.press(screen, "statscat:streaks")
	view = _view(screen)
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "current",
		"streaks did not default to current")
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "win",
		"streaks did not sort by win streak")
	var streak_row := _row(_open(DESKTOP, view), EntityLabel.club_door(c0))
	assert_eq(_cell_text(streak_row, "win"), "0", "the current win streak was wrong")
	assert_eq(_cell_text(streak_row, "clean"), "3",
		"the current clean sheet streak was wrong")
	LeagueStatsActions.press(screen, "statssub:longest")
	view = _view(screen)
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "longest",
		"the season longest toggle did not apply")
	var longest_row := _row(_open(DESKTOP, view), EntityLabel.club_door(c0))
	assert_eq(_cell_text(longest_row, "unbeaten"), "3", "the longest unbeaten run was wrong")


func test_clubs_finances_net_sign_and_wage_vs_position() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_ledger(c0, -1000000)
	_ledger(c0, 400000)
	_ledger(c1, 1200000)
	_set_table(c0, {"played": 2, "won": 2, "drawn": 0, "lost": 0, "gf": 3, "ga": 0,
		"points": 6})
	_set_table(c1, {"played": 2, "won": 0, "drawn": 0, "lost": 2, "gf": 0, "ga": 3,
		"points": 0})
	StatHubStore.shared().invalidate()
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:clubs")
	LeagueStatsActions.press(screen, "statscat:finances")
	var view := _view(screen)
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "transfers",
		"finances and transfers did not default to transfers")
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "spend",
		"transfers did not sort by spend")
	var items := _open(DESKTOP, view)
	var head := _head_texts(items)
	for label in ["SPEND", "INCOME", "NET SPEND", "CASH"]:
		assert_has(head, label, "the transfers header lost %s" % label)
	var row := _row(items, EntityLabel.club_door(c0))
	assert_eq(_cell_text(row, "net").substr(0, 1), "+",
		"a net buyer lost its plus sign")
	assert_true(MarketCurrency.format(1000000) != "", "the display currency did not format")
	LeagueStatsActions.press(screen, "statscolsort:net")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "net",
		"the net spend column did not sort")
	LeagueStatsActions.press(screen, "statssub:finance")
	view = _view(screen)
	var fin_head := _head_texts(_open(DESKTOP, view))
	for label in ["CASH", "WAGE BILL", "BUDGET", "FFP", "REP"]:
		assert_has(fin_head, label, "the finances header lost %s" % label)
	LeagueStatsActions.press(screen, "statscat:wage_position")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "delta",
		"wage vs position did not sort by delta")
	var wage_rows := _open(DESKTOP, view)
	assert_false(_of_kind(wage_rows, "statstablerow").is_empty(),
		"wage vs position rendered no rows")
	var top := _row(wage_rows, EntityLabel.club_door(c0))
	assert_true(_cell_text(top, "delta").begins_with("+")
		or _cell_text(top, "delta") == "0", "the wage delta lost its sign")
	var narrow := _head_texts(_open(PHONE, view))
	assert_has(narrow, "W-RNK", "the phone wage rank header was wrong")
	var day_before := _fresh()
	assert_not_null(day_before, "the day-one save did not reopen")
	var day_screen := _screen()
	LeagueStatsActions.press(day_screen, "statstab:clubs")
	LeagueStatsActions.press(day_screen, "statscat:wage_position")
	var day_view := _view(day_screen)
	assert_eq(str((day_view["table"] as Dictionary)["empty_note"]),
		LeagueStatsClubsModel.WAGE_NOTE, "day-one wage vs position lost its note")


func test_clubs_continental_uefa_merge_sub_views_and_phone_columns() -> void:
	var clubs := _clubs(2)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	season.save.put_meta("uefa", "on")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_club_coefficient (season_index, club_id, association, "
		+ "total) VALUES (?, ?, 'ENG', 30);", [season.save.season_index(), c0])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_club_coefficient (season_index, club_id, association, "
		+ "total) VALUES (?, ?, 'ENG', 10);", [season.save.season_index(), c1])
	StatHubStore.shared().invalidate()
	StatCohortIndex.shared().invalidate()
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:clubs")
	LeagueStatsActions.press(screen, "statsscope:continent")
	var region := str((StatCohortReads.eligible_clubs()[c0] as Dictionary)["continent"])
	(filters["clubs"] as Dictionary)["scope_id"] = region
	LeagueStatsActions.press(screen, "statscat:continental")
	var view := _view(screen)
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "uefa_five_year",
		"continental did not default to UEFA five year")
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "five_year",
		"continental did not sort by the active coefficient")
	var items := _open(DESKTOP, view)
	var head := _head_texts(items)
	for label in ["5-YR", "SEEDING", "ASSOC", "PCT"]:
		assert_has(head, label, "the UEFA header lost %s" % label)
	var row := _row(items, EntityLabel.club_door(c0))
	assert_false(row.is_empty(), "the coefficient leader is missing")
	var cells: Dictionary = (row["row"] as Dictionary)["cells"]
	var five: Dictionary = cells["five_year"] as Dictionary
	assert_true(float(five["value"]) > 0.0, "the five-year coefficient was missing")
	assert_eq(str(five["text"]), "%.2f" % float(five["value"]),
		"the five-year coefficient was not formatted to two decimals")
	assert_true(cells.has("seeding") and cells.has("assoc"),
		"the merged UEFA row lost a coefficient column")
	assert_true((cells["pct"] as Dictionary)["text"].begins_with("P"),
		"the UEFA percentile was missing")
	var narrow_head := _head_texts(_open(PHONE, view))
	assert_has(narrow_head, "5-YR", "the UEFA phone header lost its active coefficient")
	assert_has(narrow_head, "PCT", "the UEFA phone header lost its percentile")
	assert_false(narrow_head.has("SEEDING"),
		"the UEFA phone header kept every coefficient")
	LeagueStatsActions.press(screen, "statssub:uefa_seeding")
	view = _view(screen)
	assert_eq(str((view["table"] as Dictionary)["sort_col"]), "seeding",
		"UEFA seeding did not sort by seeding")
	assert_has(_head_texts(_open(PHONE, view)), "SEEDING",
		"the UEFA seeding phone header was wrong")
	LeagueStatsActions.press(screen, "statssub:conmebol_rank")
	view = _view(screen)
	var conmebol_head := _head_texts(_open(DESKTOP, view))
	assert_has(conmebol_head, "RANK", "CONMEBOL lost its rank column")
	assert_has(conmebol_head, "COUNTRY", "CONMEBOL lost its country column")
	assert_false(_head_texts(_open(PHONE, view)).has("COUNTRY"),
		"the CONMEBOL phone header kept its country column")


func test_curated_tabs_keep_state_independent_and_clear_search() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:players")
	LeagueStatsActions.press(screen, "statscat:career")
	LeagueStatsActions.press(screen, "statsscope:country")
	_view(screen)
	var players := filters["players"] as Dictionary
	LeagueStatsActions.press(screen, "statstab:clubs")
	var clubs := filters["clubs"] as Dictionary
	LeagueStatsActions.press(screen, "statscat:streaks")
	_view(screen)
	var clubs_scope := str(clubs["scope_id"])
	LeagueStatsActions.press(screen, "statstab:players")
	assert_eq(str(players["category"]), "career", "players lost its category")
	assert_eq(str(players["sub"]), "goals", "players lost its sub-view")
	assert_eq(str(filters["scope"]), "country", "players lost its scope")
	assert_eq(int(filters.get("page", 0)), 1, "the players page did not restore")
	LeagueStatsActions.press(screen, "statstab:clubs")
	assert_eq(str(clubs["category"]), "streaks", "clubs lost its category")
	assert_eq(str(clubs["sub"]), "current", "clubs lost its sub-view")
	assert_eq(str(clubs["scope_id"]), clubs_scope, "clubs lost its scope choice")
	assert_eq(str(filters["tab"]), "clubs", "the clubs tab did not stay active")


func test_curated_table_headers_emit_wired_sort_doors() -> void:
	var clubs := _clubs(2)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_fixture("hd1", c0, c1, 2, 0, "2026-09-01")
	_set_table(c0, {"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 2, "ga": 0,
		"points": 3})
	_set_table(c1, {"played": 1, "won": 0, "drawn": 0, "lost": 1, "gf": 0, "ga": 2,
		"points": 0})
	_seed_full_stats(2)
	_stat(_pid(c0), c0, 2, 2, 1)
	StatHubStore.shared().invalidate()
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:players")
	LeagueStatsActions.press(screen, "statscat:season_leaders")
	var pview := _view(screen)
	var pitems := _open(DESKTOP, pview)
	var pdoors := _sort_doors(pitems)
	assert_true(pdoors.has("statscolsort:contrib"),
		"the players G+A header lost its sort door")
	for raw in pitems:
		assert_false(str((raw as Dictionary).get("id", "")).begins_with("statssort:"),
			"a players header emitted the old statssort door")
	assert_true(LeagueStatsActions.press(screen, str(pdoors[0])),
		"a players header door did not sort")
	LeagueStatsActions.press(screen, "statstab:clubs")
	var cview := _view(screen)
	var citems := _open(DESKTOP, cview)
	var cdoors := _sort_doors(citems)
	assert_true(cdoors.has("statscolsort:points"),
		"the clubs points header lost its sort door")
	for raw in citems:
		assert_false(str((raw as Dictionary).get("id", "")).begins_with("statssort:"),
			"a clubs header emitted the old statssort door")
	for raw in cdoors:
		assert_true(LeagueStatsActions.press(screen, str(raw)),
			"%s did not sort from the clubs header" % str(raw))


func test_players_custom_sort_uses_mapped_cells() -> void:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_fixture("sf1", c0, c1, 2, 0, "2026-09-01")
	_seed_full_stats(2)
	var pairs := [[_pid(c0), c0], [_pid(c1), c1]]
	if _player_name(str(pairs[1][0])) < _player_name(str(pairs[0][0])):
		pairs.reverse()
	var alpha_first := str(pairs[0][0])
	var alpha_first_club := str(pairs[0][1])
	var alpha_last := str(pairs[1][0])
	var alpha_last_club := str(pairs[1][1])
	_stat(alpha_first, alpha_first_club, 2, 1, 4)
	_stat(alpha_last, alpha_last_club, 2, 3, 0)
	_form(alpha_first, "sf1", "2026-09-01", 8.0)
	_form(alpha_last, "sf1", "2026-09-01", 5.0)
	var keepers := [[_pid(c0, true), c0], [_pid(c1, true), c1]]
	if _player_name(str(keepers[1][0])) < _player_name(str(keepers[0][0])):
		keepers.reverse()
	_stat(str(keepers[0][0]), str(keepers[0][1]), 2, 0, 0, 7)
	_stat(str(keepers[1][0]), str(keepers[1][1]), 2, 0, 0, 1)
	StatHubStore.shared().invalidate()
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:players")
	LeagueStatsActions.press(screen, "statscat:season_leaders")
	LeagueStatsActions.press(screen, "statssub:contributions")
	_view(screen)
	assert_true(LeagueStatsActions.press(screen, "statscolsort:contrib"),
		"the G+A sort did not fire")
	var rows := _last_page_ids(screen, screen.state.stats_filter, _view(screen))
	assert_true(rows.size() >= 2, "the G+A sort lost its rows")
	assert_eq(str(rows[rows.size() - 2]), alpha_last,
		"the ascending G+A sort did not use the combined mapped value")
	assert_eq(str(rows[rows.size() - 1]), alpha_first,
		"the G+A sort lost its top contributor")
	LeagueStatsActions.press(screen, "statscat:form_rating")
	_view(screen)
	assert_true(LeagueStatsActions.press(screen, "statscolsort:rating"),
		"the rating sort did not fire")
	rows = _row_ids(_view(screen))
	assert_eq(str(rows[0]), alpha_last,
		"the ascending rating sort did not use the mapped form value")
	LeagueStatsActions.press(screen, "statscat:season_leaders")
	LeagueStatsActions.press(screen, "statssub:clean_sheets")
	_view(screen)
	assert_true(LeagueStatsActions.press(screen, "statscolsort:clean"),
		"the clean sheet sort did not fire")
	rows = _last_page_ids(screen, screen.state.stats_filter, _view(screen))
	assert_true(rows.size() >= 2, "the clean sheet sort lost its rows")
	assert_eq(str(rows[rows.size() - 2]), str(keepers[1][0]),
		"the ascending clean sheet sort did not use the mapped clean value")
	assert_eq(str(rows[rows.size() - 1]), str(keepers[0][0]),
		"the clean sheet sort lost its higher keeper")
	LeagueStatsActions.press(screen, "statscat:squad_talent")
	LeagueStatsActions.press(screen, "statssub:risers")
	LeagueStatsActions.press(screen, "statspos:all")
	var month := StatCohortExtraValues.season_start_month()
	assert_true(month.length() == 7, "the season start month was unavailable")
	for raw in [[alpha_first, 70, 76], [alpha_last, 60, 62]]:
		var pid := str(raw[0])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
			+ "curve_seed, base_ovr) VALUES (?, 90, 27.0, 1, ?);", [pid, int(raw[1])])
		PLDatabase.execute("DELETE FROM player_development_history WHERE player_id = ?;", [pid])
		PLDatabase.execute(
			"INSERT INTO player_development_history (player_id, month_key, age_years, ovr) "
			+ "VALUES (?, ?, 25.0, ?);", [pid, month, int(raw[1])])
		_set_player(pid, {"ovr": int(raw[2])})
	StatHubStore.shared().invalidate()
	_view(screen)
	assert_true(LeagueStatsActions.press(screen, "statscolsort:delta"),
		"the OVR delta sort did not fire")
	rows = _row_ids(_view(screen))
	assert_true(rows.size() >= 2, "the OVR delta sort lost its risers")
	assert_eq(str(rows[0]), alpha_last,
		"the ascending OVR delta sort did not use the mapped delta value")
	assert_eq(str(rows[1]), alpha_first,
		"the OVR delta sort lost its bigger riser")
