extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_stats_hub_records")
var CACHE_DIR := TestScratch.dir("cache_test_stats_hub_records")
const SEED := 2091
const PRISTINE := "_pristine.sqlite"
const PL := "PL"
const DESKTOP := Vector2(1600, 900)
const LAPTOP := Vector2(800, 900)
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
	var pages := FakePages.new()

	func refresh() -> void:
		refreshes += 1


class FakePages:
	extends RefCounted
	var reports: Array = []

	func show_report(fixture_id: String) -> void:
		reports.append(fixture_id)


func before_all() -> void:
	add_child(sheet.strip)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestWorldCache.open("Stats Hub Records", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared stats hub records season was not created")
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
	assert_not_null(season, "the pristine stats hub records save did not reopen")
	StatHubStore.shared().invalidate()
	StatCohortIndex.shared().invalidate()
	return season


func _clubs(count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT ?;", [PL, count]):
		out.append(str(row["id"]))
	return out


func _pid(club_id: String, keeper: bool = false) -> String:
	var sql := "SELECT id FROM player WHERE club_id = ? "
	sql += "AND (role = 'GK' OR pos = 'GK')" if keeper \
		else "AND role <> 'GK' AND pos <> 'GK'"
	sql += " ORDER BY id LIMIT 1;"
	return str(PLDatabase.row(sql, [club_id]).get("id", ""))


func _fixture(fid: String, home: String, away: String, home_goals: int,
		away_goals: int, kickoff: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, home_goals, away_goals, status) "
		+ "VALUES (?, ?, 1, ?, '15:00', ?, ?, ?, ?, 'played');",
		[fid, PL, kickoff, home, away, home_goals, away_goals])


func _stat(pid: String, club: String, apps: int, goals: int, assists: int,
		clean: int = 0) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0, ?);",
		[pid, PL, club, season.save.season_index(), apps, goals, assists, clean])


func _seed_records() -> String:
	var clubs := _clubs(4)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	var c2: String = clubs[2]
	var c3: String = clubs[3]
	_fixture("rec1", c0, c1, 6, 0, "2026-09-01")
	_fixture("rec2", c1, c2, 4, 1, "2026-09-02")
	_fixture("rec3", c2, c3, 3, 3, "2026-09-03")
	_fixture("rec4", c0, c2, 2, 0, "2026-09-04")
	_fixture("rec5", c1, c0, 0, 1, "2026-09-05")
	_fixture("rec6", c0, c3, 2, 0, "2026-09-06")
	StatHubStore.shared().invalidate()
	return c0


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


func _notes(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note":
			out.append(str(item.get("label", "")))
	return out


func _captions(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "caption":
			out.append(str(item.get("label", "")))
	return out


func test_matchdays_keeps_its_controls_and_offers_three_sections() -> void:
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:records")
	var filters: Dictionary = screen.state.stats_filter
	assert_eq(str(filters["tab"]), "matchdays", "the records alias lost the matchdays tab")
	assert_eq(str((filters["matchdays"] as Dictionary)["sec"]), "matchdays",
		"the records alias did not land on the matchdays section")
	var view := _view(screen)
	assert_eq(str(view["rec_section"]), "matchdays", "matchdays was not the default section")
	var labels: Array = []
	for raw in view["rec_subs"]:
		labels.append(str((raw as Dictionary)["label"]))
	assert_eq(labels, ["MATCHDAYS", "RECORDS", "BEST XI"],
		"the sub-section bar was wrong")
	var items := _open(DESKTOP, view)
	for need in ["statsrecsub:matchdays", "statsrecsub:records", "statsrecsub:best_xi",
			"stats:reports", "statsteam", "statsmonth:-1", "statsmonth:1",
			"statsstat:goals", "statsstat:assists", "statsleague:"]:
		assert_false(_item(items, need).is_empty(), "matchdays lost %s" % need)
	assert_true(bool(_item(items, "statstab:records").get("selected", false)),
		"the top tab was not the matchdays and records tab")
	assert_true(LeagueStatsActions.press(screen, "statsrecsub:records"),
		"the records pill did not apply")
	assert_eq(str((filters["matchdays"] as Dictionary)["sec"]), "records",
		"the records pill did not store its section")
	assert_true(LeagueStatsActions.press(screen, "statsrecsub:best_xi"),
		"the best XI pill did not apply")
	assert_eq(str((filters["matchdays"] as Dictionary)["sec"]), "best_xi",
		"the best XI pill did not store its section")
	assert_false(LeagueStatsActions.press(screen, "statsrecsub:nope"),
		"an unknown sub-section was accepted")


func test_records_renders_broadcast_sections_and_opens_reports() -> void:
	var c0 := _seed_records()
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:records")
	LeagueStatsActions.press(screen, "statsrecsub:records")
	var view := _view(screen)
	var records: Dictionary = view["records"]
	var wins: Array = records["biggest_wins"]
	assert_eq((wins as Array).size(), 5, "biggest wins did not cap at five")
	assert_eq(str((wins[0] as Dictionary)["fixture_id"]), "rec1",
		"the biggest win was wrong")
	assert_eq(str((wins[0] as Dictionary)["home_club_id"]), c0,
		"the biggest win lost its home club")
	var items := _open(DESKTOP, view)
	var captions := _captions(items)
	for label in ["BIGGEST WINS", "HIGHEST-SCORING MATCHES", "LONGEST SEASON STREAKS",
			"LONGEST WIN STREAKS", "LONGEST UNBEATEN STREAKS"]:
		assert_has(captions, label, "the records view lost %s" % label)
	var rows := _of_kind(items, "recordrow")
	assert_gte(rows.size(), 10, "the records view rendered too few match rows")
	var first := _item(items, "match:rec1")
	assert_false(first.is_empty(), "the biggest win row lost its match report door")
	assert_eq(str(first.get("pill", "")), "+6", "the margin pill was wrong")
	var scoring := _item(items, "match:rec3")
	assert_eq(str(scoring.get("pill", "")), "6G", "the goal-count pill was wrong")
	var streaks := _of_kind(items, "streakrow")
	assert_false(streaks.is_empty(), "the streak cards rendered no clubs")
	var top_streak := _item(items, EntityLabel.club_door(c0))
	assert_eq(str(top_streak.get("value", "")), "4W", "the win streak value was wrong")
	assert_true(LeagueReportActions.press(screen, "match:rec1"),
		"the match report door was not handled")
	assert_eq((screen.pages as FakePages).reports, ["rec1"],
		"the match report door opened another fixture")
	assert_false(_item(items, "statsscope:league").is_empty(),
		"the records view lost its scope bar")


func test_records_scope_day_one_notes_and_responsive_grid() -> void:
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:records")
	LeagueStatsActions.press(screen, "statsrecsub:records")
	var day := _view(screen)
	assert_eq(str((day["records"] as Dictionary)["records_note"]),
		LeagueStatsRecordsModel.RECORDS_NOTE, "day-one records lost its note")
	assert_eq(str((day["records"] as Dictionary)["streaks_note"]),
		LeagueStatsRecordsModel.STREAKS_NOTE, "day-one streaks lost its note")
	var day_items := _open(DESKTOP, day)
	var notes := _notes(day_items)
	assert_has(notes, LeagueStatsRecordsModel.RECORDS_NOTE,
		"day-one records did not render its note")
	assert_has(notes, LeagueStatsRecordsModel.STREAKS_NOTE,
		"day-one streaks did not render its note")
	_fresh()
	var c0 := _seed_records()
	screen = _screen()
	LeagueStatsActions.press(screen, "statstab:records")
	LeagueStatsActions.press(screen, "statsrecsub:records")
	var view := _view(screen)
	var wide := _open(DESKTOP, view)
	var win_caption := {}
	var high_caption := {}
	for raw in _of_kind(wide, "caption"):
		var item: Dictionary = raw
		if str(item.get("label", "")) == "BIGGEST WINS":
			win_caption = item
		elif str(item.get("label", "")) == "HIGHEST-SCORING MATCHES":
			high_caption = item
	assert_eq((win_caption["rect"] as Rect2).position.y,
		(high_caption["rect"] as Rect2).position.y,
		"wide desktop did not place two sections side by side")
	assert_ne((win_caption["rect"] as Rect2).position.x,
		(high_caption["rect"] as Rect2).position.x,
		"the side-by-side sections shared one column")
	var phone := _open(PHONE, view)
	for raw in _of_kind(phone, "caption"):
		var item: Dictionary = raw
		if str(item.get("label", "")) == "BIGGEST WINS":
			win_caption = item
		elif str(item.get("label", "")) == "HIGHEST-SCORING MATCHES":
			high_caption = item
	assert_true((high_caption["rect"] as Rect2).position.y
		> (win_caption["rect"] as Rect2).position.y,
		"phone did not stack the sections")
	assert_eq((high_caption["rect"] as Rect2).position.x, 24.0,
		"the stacked section left the margin")
	assert_false(c0 == "", "the seeded club vanished")


func test_best_xi_formation_cards_and_lineup_list() -> void:
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:records")
	LeagueStatsActions.press(screen, "statsrecsub:best_xi")
	var filters: Dictionary = screen.state.stats_filter
	assert_eq(str((filters["matchdays"] as Dictionary)["sec"]), "best_xi",
		"the best XI section did not stick")
	var view := _view(screen)
	var best: Dictionary = view["best_xi"]
	assert_eq(str(best["header"]), "PRE-SEASON BEST XI · 4-3-3",
		"day-one best XI lost its pre-season header")
	assert_eq(str(best["sub"]), "RANKED BY OVERALL RATING",
		"day-one best XI lost its rating caption")
	var wide := _open(DESKTOP, view)
	assert_eq(_of_kind(wide, "bestxiframe").size(), 1,
		"the wide best XI lost its framed pitch card")
	var cards := _of_kind(wide, "bestxicard")
	assert_eq(cards.size(), 11, "the wide best XI did not lay out eleven slots")
	var players := 0
	for raw in cards:
		var card: Dictionary = raw
		if not bool(card.get("placeholder", false)):
			players += 1
			assert_true(str(card.get("id", "")).begins_with("player:"),
				"a best XI card lost its player door")
	assert_gt(players, 0, "the pre-season best XI picked no players")
	var wide_text := _open(DESKTOP, view)
	var header_seen := false
	for raw in _of_kind(wide_text, "caption"):
		if str((raw as Dictionary).get("label", "")) == "PRE-SEASON BEST XI · 4-3-3":
			header_seen = true
	assert_true(header_seen, "the best XI header was not laid out")
	var laptop := _open(LAPTOP, view)
	var rows := _of_kind(laptop, "bestxirow")
	assert_eq(rows.size(), 11, "the narrow best XI did not list eleven slots")
	var captions := _captions(laptop)
	for label in ["GOALKEEPER", "DEFENSE", "MIDFIELD", "ATTACK"]:
		assert_has(captions, label, "the narrow best XI lost its %s line" % label)
	var phone := _open(PHONE, view)
	var phone_rows := _of_kind(phone, "bestxirow")
	assert_eq(phone_rows.size(), 11, "the phone best XI lost a slot")
	var seen_doors := 0
	for raw in phone_rows:
		var row: Dictionary = raw
		if not bool(row.get("placeholder", false)):
			seen_doors += 1
			assert_true(str(row.get("id", "")).begins_with("player:"),
				"a lineup row lost its player door")
	assert_gt(seen_doors, 0, "the phone lineup listed no starters")
	assert_false((sheet.names.zones as Array).is_empty(),
		"the best XI registered no hold zones")
	var laptop_y := {}
	for raw in _of_kind(laptop, "bestxirow"):
		var row: Dictionary = raw
		var box: Rect2 = row["rect"]
		laptop_y[box.position.x] = true
	assert_true(laptop_y.size() >= 2, "the tablet lineup did not use two columns")
	var phone_y := {}
	for raw in _of_kind(phone, "bestxirow"):
		phone_y[(raw as Dictionary)["rect"].position.x] = true
	assert_eq(phone_y.size(), 1, "the phone lineup did not use one column")


func test_best_xi_switches_to_season_mode_after_matches() -> void:
	var c0 := _seed_records()
	var scorer := _pid(c0)
	_stat(scorer, c0, 2, 5, 2)
	StatHubStore.shared().invalidate()
	var screen := _screen()
	LeagueStatsActions.press(screen, "statstab:records")
	LeagueStatsActions.press(screen, "statsrecsub:best_xi")
	var view := _view(screen)
	var best: Dictionary = view["best_xi"]
	assert_eq(str(best["mode"]), "season", "played matches did not switch the best XI season")
	assert_eq(str(best["header"]), "SEASON BEST XI · 4-3-3",
		"the season best XI lost its header")
	assert_true(str(best["sub"]).begins_with("MIN "), "the season best XI lost its min apps")
	assert_gt(int(best["min_apps"]), 0, "the season best XI asked for zero apps")
	var items := _open(DESKTOP, view)
	var found := _item(items, EntityLabel.player_door(scorer))
	assert_false(found.is_empty(), "the in-form scorer missed the best XI")
	assert_true(str(found.get("output", "")).contains("G"),
		"the season output lost the goals count")


func test_explorer_groups_attributes_and_shows_the_meaning_strip() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:explorer")
	LeagueStatsActions.press(screen, "statskind:players")
	LeagueStatsActions.press(screen, "statsfamily:attributes")
	var view := _view(screen)
	var groups: Array = view["hub_attr_groups"]
	assert_eq(groups.size(), 8, "the attribute group row was wrong")
	assert_eq(str((groups[0] as Dictionary)["id"]), "core",
		"the attribute groups did not start with core")
	assert_eq(str((groups[0] as Dictionary)["selected"]), "true",
		"core was not selected by default")
	assert_eq((view["hub_metrics"] as Array).size(), 6,
		"the core group did not show its six chips")
	assert_true(str(view["hub_meaning"]) != "", "the explorer lost its meaning strip")
	var items := _open(DESKTOP, view)
	for need in ["statsattrgrp:core", "statsattrgrp:goalkeeping",
			"statsmetric:player.pac", "statspos:all"]:
		assert_false(_item(items, need).is_empty(), "explorer lost %s" % need)
	assert_has(_notes(items), str(view["hub_meaning"]),
		"the explorer did not lay out its meaning strip")
	assert_true(LeagueStatsActions.press(screen, "statsattrgrp:goalkeeping"),
		"the goalkeeping group did not apply")
	view = _view(screen)
	assert_eq(str((filters["explorer"] as Dictionary)["player_metric"]), "player.gk_div",
		"the goalkeeping group did not pick its first metric")
	assert_eq((view["hub_metrics"] as Array).size(), 10,
		"the goalkeeping group did not show ten chips")
	assert_true(LeagueStatsActions.press(screen, "statsmetric:player.gk_reflexes"),
		"the goalkeeper reflex metric did not apply")
	view = _view(screen)
	assert_eq(str((filters["explorer"] as Dictionary)["player_metric"]),
		"player.gk_reflexes", "the goalkeeper reflex metric did not stick")
	assert_true(str(view["hub_meaning"]).to_lower().contains("reflex"),
		"the meaning strip did not follow the metric")
	LeagueStatsActions.press(screen, "statsfamily:overall")
	view = _view(screen)
	assert_true((view["hub_attr_groups"] as Array).is_empty(),
		"a non-attribute family kept the attribute group row")
	assert_false(str(view["hub_meaning"]) == "",
		"a non-attribute family lost its meaning strip")
	var phone := _open(PHONE, view)
	var player_row := {}
	for raw in _of_kind(phone, "hubrow"):
		var row: Dictionary = raw
		if bool(row.get("player", false)):
			player_row = row
			break
	assert_false(player_row.is_empty(), "the phone explorer listed no players")
	assert_false(_item(phone, EntityLabel.club_door(str(player_row["row"]["club_id"]))).is_empty(),
		"the explorer player row lost its club link")


func test_explorer_paginates_past_fifty_rows() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:explorer")
	LeagueStatsActions.press(screen, "statskind:players")
	LeagueStatsActions.press(screen, "statsfamily:overall")
	var view := _view(screen)
	assert_gte(int(view["hub_total_pages"]), 2,
		"the explorer did not paginate a large player cohort")
	var items := _open(DESKTOP, view)
	assert_false(_item(items, "statspage:1").is_empty(),
		"the explorer lost its next page button")
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the explorer page turn was refused")
	assert_eq(int((filters["explorer"] as Dictionary)["page"]), 1,
		"the explorer page did not move")
	view = _view(screen)
	assert_eq(int(view["hub_page"]), 1, "the explorer did not stay on page two")


func test_overview_view_all_routes_to_records_and_best_xi() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statscard:view_all:season_records")
	assert_eq(str(filters["tab"]), "matchdays", "season records did not open matchdays")
	assert_eq(str((filters["matchdays"] as Dictionary)["sec"]), "records",
		"season records did not open the records section")
	LeagueStatsActions.press(screen, "statstab:overview")
	LeagueStatsActions.press(screen, "statscard:view_all:best_xi")
	assert_eq(str(filters["tab"]), "matchdays", "best XI did not open matchdays")
	assert_eq(str((filters["matchdays"] as Dictionary)["sec"]), "best_xi",
		"best XI did not open the best XI section")
	LeagueStatsActions.press(screen, "statstab:overview")
	LeagueStatsActions.press(screen, "statscard:view_all:in_form_clubs")
	assert_eq(str(filters["tab"]), "clubs", "in-form clubs did not open clubs")
	assert_eq(str((filters["clubs"] as Dictionary)["category"]), "table_form",
		"in-form clubs did not open table and form")
	assert_eq(str((filters["clubs"] as Dictionary)["sub"]), "form",
		"in-form clubs did not open the form toggles")


func test_explorer_deep_link_keeps_non_core_attribute_group() -> void:
	assert_eq(LeagueStatsExplorerSpec.group_for("player.finishing"), "attacking",
		"the finishing attribute mapped to the wrong group")
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:explorer")
	var explorer: Dictionary = filters["explorer"]
	explorer["explore_kind"] = "players"
	explorer["player_family"] = "attributes"
	explorer["player_metric"] = "player.finishing"
	explorer["attr_group"] = "core"
	var view := _view(screen)
	assert_eq(str((filters["explorer"] as Dictionary)["attr_group"]), "attacking",
		"a non-core attribute deep link kept the core group")
	assert_eq(str((filters["explorer"] as Dictionary)["player_metric"]),
		"player.finishing", "the deep link attribute reset to core")
	assert_eq(str(view["hub_metric"]), "player.finishing",
		"the explorer metric reset to core")
	var selected := ""
	for raw in view["hub_attr_groups"]:
		if bool((raw as Dictionary).get("selected", false)):
			selected = str((raw as Dictionary).get("id", ""))
	assert_eq(selected, "attacking", "the attacking group was not selected")
	var ids: Array = []
	for raw in view["hub_metrics"]:
		ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(ids.has("player.finishing"), "the finishing chip was not in the group")
	assert_false(ids.has("player.pac"), "the core group chips leaked into the attacking group")


func test_best_xi_wide_card_puts_output_on_the_third_line() -> void:
	var board := Control.new()
	add_child(board)
	var node := StatsBestXiRows.make_card(board, 0)
	var rect := Rect2(0.0, 0.0, 220.0, LeagueStatsBestXiLayout.card_height())
	var club_id := str(_clubs(1)[0])
	StatsBestXiRows.card_at(node, rect, {"row": {"id": "P1", "name": "Test Player",
		"club_id": club_id, "club_name": "Test Club", "position": "ST", "starred": false},
		"rating": "7.55", "output": "7A"})
	var club: Label = node["club"] as Label
	var output: Label = node["output"] as Label
	assert_true(output.visible, "the wide best XI card hid its stat output")
	assert_almost_eq(output.position.y, club.position.y, 4.0,
		"the wide best XI stat output did not sit on the third line with the club")
	assert_true(output.position.y > rect.size.y * 0.5,
		"the wide best XI stat output stayed at the card centre")
	board.queue_free()
