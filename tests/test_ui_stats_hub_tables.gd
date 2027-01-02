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
