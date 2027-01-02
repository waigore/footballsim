extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_stats_hub_tabs")
var CACHE_DIR := TestScratch.dir("cache_test_stats_hub_tabs")
const SEED := 2087
const PRISTINE := "_pristine.sqlite"
const PL := "PL"
const DESKTOP := Vector2(1600, 900)
const LAPTOP := Vector2(1024, 768)
const PHONE := Vector2(411, 914)
const MARGIN := 24.0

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
	var body: Variant = null

	func refresh() -> void:
		refreshes += 1


class FakeBody:
	extends RefCounted
	var scrolled := -1.0

	func scroll_to(at: float) -> void:
		scrolled = at


func before_all() -> void:
	add_child(sheet.strip)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestWorldCache.open("Stats Hub Tabs", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared stats hub tabs season was not created")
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
	assert_not_null(season, "the pristine stats hub tabs save did not reopen")
	StatHubStore.shared().invalidate()
	return season


func _clubs(count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT ?;", [PL, count]):
		out.append(str(row["id"]))
	return out


func _pid(club_id: String) -> String:
	var sql := "SELECT id FROM player WHERE club_id = ? "
	sql += "AND role <> 'GK' AND pos <> 'GK' ORDER BY id LIMIT 1;"
	return str(PLDatabase.row(sql, [club_id]).get("id", ""))


func _stat(pid: String, club: String, goals: int, assists: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_player_stat (player_id, competition_id, club_id, "
		+ "season_index, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (?, ?, ?, ?, 2, ?, ?, 0, 0, 0);",
		[pid, PL, club, season.save.season_index(), goals, assists])


func _seed_full_stats(apps: int = 2) -> void:
	var columns := ["player_id", "competition_id", "club_id", "season_index", "apps"]
	var rows: Array = []
	var season_index := season.save.season_index()
	for row in PLDatabase.rows(
			"SELECT p.id AS id, p.club_id AS club_id FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ?;", [PL]):
		rows.append([str(row["id"]), PL, str(row["club_id"]), season_index, apps])
	PLDatabase.insert_many("league_player_stat", columns, rows)


func _fixture(fid: String, home: String, away: String, home_goals: int,
		away_goals: int, kickoff: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, home_goals, away_goals, status) "
		+ "VALUES (?, ?, 1, ?, '15:00', ?, ?, ?, ?, 'played');",
		[fid, PL, kickoff, home, away, home_goals, away_goals])


func _form(pid: String, fid: String, kickoff: String, rating: float) -> void:
	PlayerForm.upsert({"player_id": pid, "fixture_id": fid, "kickoff": kickoff,
		"rating": rating})


func _ledger(club: String, amount: int) -> void:
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount) "
		+ "VALUES (?, '2026-08-20', ?, 'fee', ?);",
		[season.save.season_index(), club, amount])


func _seed_season() -> String:
	var clubs := _clubs(2)
	var c0: String = clubs[0]
	var c1: String = clubs[1]
	_fixture("t1", c0, c1, 3, 0, "2026-09-01")
	_fixture("t2", c0, c1, 2, 1, "2026-09-02")
	var scorer := _pid(c0)
	_seed_full_stats(2)
	_stat(scorer, c0, 4, 2)
	_form(scorer, "t-f", "2026-09-01", 8.0)
	_ledger(c0, -700000)
	StatHubStore.shared().invalidate()
	return scorer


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


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for raw in items:
		if str((raw as Dictionary).get("kind", "")) == kind:
			out.append(raw)
	return out


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func _card_ids(overview: Dictionary) -> Array:
	var out: Array = []
	for raw in overview.get("cards", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _card_item(items: Array, card_id: String) -> Dictionary:
	for raw in _of_kind(items, "card"):
		var card: Dictionary = (raw as Dictionary)["card"]
		if str(card.get("id", "")) == card_id:
			return raw
	return {}


func _card_rows(items: Array, card_id: String) -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "cardrow":
			continue
		if str(item.get("card", "")) == card_id:
			out.append(item)
	return out


func test_overview_is_the_default_with_five_tabs_and_league_defaults() -> void:
	var screen := _screen()
	var view := _view(screen)
	assert_eq(str(view["tab"]), "overview", "stats did not open on the OVERVIEW tab")
	assert_eq(str(view["hub_scope"]), "league", "stats did not open on the league scope")
	var ids: Array = StatCohortIndex.shared().scope_ids(StatMetrics.LEAGUE)
	assert_eq(str(view["hub_scope_id"]), str(ids[0]),
		"overview did not open on the first active domestic league")
	assert_eq(str(view["hub_status"]), "PRE-SEASON",
		"a day-one overview missed its pre-season readout")
	var items := _open(DESKTOP, view)
	assert_eq(_of_kind(items, "choice").size(), 5, "the shell should render five tabs")
	for id in ["statstab:overview", "statstab:players", "statstab:clubs",
			"statstab:records", "statstab:explorer"]:
		assert_false(_item(items, id).is_empty(), "the tab bar missed %s" % id)
	var scopes: Array = []
	for raw in _of_kind(items, "chip"):
		var id := str((raw as Dictionary).get("id", ""))
		if id.begins_with("statsscope:"):
			scopes.append(id)
	assert_eq(scopes, ["statsscope:league", "statsscope:country",
		"statsscope:continent", "statsscope:world"], "overview scope pills were wrong")
	assert_true(_item(items, "statsquery").is_empty(),
		"overview must not carry a search field")


func test_tabs_keep_independent_scope_and_clear_search() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	_view(screen)
	LeagueStatsActions.press(screen, "statsscope:country")
	var overview_country := str(filters["scope_id"])
	assert_eq(str(filters["scope"]), "country", "overview scope did not change")
	assert_true(overview_country != "", "country scope missed its first choice")
	LeagueStatsActions.press(screen, "statstab:players")
	assert_eq(str(filters["tab"]), "players", "the players tab did not open")
	assert_eq(str(filters.get("scope", "")), "league",
		"players did not open on its own league default")
	LeagueStatsActions.press(screen, "statsscope:country")
	var players_country := str(filters["scope_id"])
	filters["query"] = "ars"
	filters["page"] = 3
	LeagueStatsActions.press(screen, "statstab:clubs")
	assert_eq(str(filters["tab"]), "clubs", "the clubs tab did not open")
	assert_eq(str(filters.get("scope", "")), "league",
		"clubs did not open on its own league default")
	LeagueStatsActions.press(screen, "statstab:players")
	assert_eq(str(filters["scope"]), "country", "players lost its saved scope")
	assert_eq(str(filters["scope_id"]), players_country, "players lost its saved scope choice")
	assert_eq(str(filters.get("query", "")), "", "tab switching did not clear the search text")
	assert_eq(int(filters.get("page", 0)), 1, "tab switching did not reset the page")
	assert_true((filters.get("focus", {}) as Dictionary).is_empty(),
		"tab switching did not clear the focus highlight")
	LeagueStatsActions.press(screen, "statstab:overview")
	assert_eq(str(filters["scope_id"]), overview_country, "overview lost its saved scope choice")
	assert_true(LeagueStatsActions.press(screen, "statstab:records"),
		"the records alias did not open the matchdays tab")
	assert_eq(str(filters["tab"]), "matchdays",
		"the records alias did not normalize to the matchdays tab")
	filters["tab"] = "records"
	_view(screen)
	assert_eq(str(filters["tab"]), "matchdays",
		"a legacy records tab value was not normalized")


func test_overview_day_one_renders_preseason_cards_and_banner() -> void:
	var screen := _screen()
	var view := _view(screen)
	var overview: Dictionary = view["overview"]
	assert_eq(str(overview["mode"]), "preseason", "a fresh save was not pre-season")
	assert_eq(_card_ids(overview), ["top_rated", "most_valuable", "best_youngsters",
		"richest_clubs", "highest_wage_bills", "best_xi"],
		"pre-season cards were wrong or missing")
	assert_true(str(overview["banner"]) != "",
		"a day-one overview missed its pre-season banner")
	var items := _open(DESKTOP, view)
	assert_eq(_of_kind(items, "card").size(), 6, "the overview grid lost a card")
	for raw in _card_ids(overview):
		var card_id := str(raw)
		assert_false(_card_item(items, card_id).is_empty(),
			"the %s card was not laid out" % card_id)
		assert_false(_item(items, "statscard:view_all:" + card_id).is_empty(),
			"the %s card missed its VIEW ALL door" % card_id)
		var rows := _card_rows(items, card_id)
		assert_true(rows.size() > 0 and rows.size() <= 5,
			"the %s card broke its five-row cap" % card_id)
	assert_true(_item(items, "statscard:view_all:richest_clubs")["rect"].size.x >= 88.0,
		"a card VIEW ALL button collapsed below its minimum width")
	var club_card := _card_rows(items, "richest_clubs")
	assert_true(club_card.all(func(r: Dictionary) -> bool:
		return str(r.get("id", "")).begins_with("club:")),
		"a richest-clubs row missed its club door")
	var rated_card := _card_rows(items, "top_rated")
	assert_true(rated_card.all(func(r: Dictionary) -> bool:
		return str(r.get("id", "")).begins_with("player:")),
		"a top-rated row missed its player door")


func test_overview_season_cards_and_view_all_drilldown() -> void:
	var scorer := _seed_season()
	var screen := _screen()
	var view := _view(screen)
	var overview: Dictionary = view["overview"]
	assert_eq(str(overview["mode"]), "season",
		"played matches did not switch the overview to season mode")
	assert_eq(str(view["hub_status"]), "2 PLAYED", "the status readout missed the played count")
	assert_eq(str(overview["banner"]), "", "a season overview kept the pre-season banner")
	assert_eq(_card_ids(overview), ["top_scorers", "in_form_clubs", "transfer_spend",
		"best_youngsters", "best_xi", "season_records"],
		"season cards were wrong or missing")
	var items := _open(DESKTOP, view)
	var scorer_rows := _card_rows(items, "top_scorers")
	assert_true(scorer_rows.any(func(r: Dictionary) -> bool:
		return str(r.get("id", "")) == "player:" + scorer),
		"the top scorer row did not open its player door")
	var form_rows := _card_rows(items, "in_form_clubs")
	assert_true(form_rows.any(func(r: Dictionary) -> bool:
		return str(r.get("id", "")).begins_with("club:")),
		"an in-form club row missed its club door")
	var record_rows := _card_rows(items, "season_records")
	assert_true(record_rows.any(func(r: Dictionary) -> bool:
		return str(r.get("id", "")) != ""),
		"a season record row missed its door")
	LeagueStatsActions.press(screen, "statsscope:country")
	var filters: Dictionary = screen.state.stats_filter
	var country_id := str(filters["scope_id"])
	assert_true(LeagueStatsActions.press(screen, "statscard:view_all:top_scorers"),
		"the top scorers VIEW ALL door did not fire")
	assert_eq(str(filters["tab"]), "players",
		"VIEW ALL on top scorers did not open the players tab")
	assert_eq(str(filters["scope"]), "country", "VIEW ALL did not copy the overview scope")
	assert_eq(str(filters["scope_id"]), country_id,
		"VIEW ALL did not copy the overview scope choice")
	assert_eq(str(filters["category"]), "season_leaders",
		"VIEW ALL did not set the season category")
	assert_eq(str(filters["sub"]), "goals", "VIEW ALL did not set the goals sub-view")
	assert_eq(str(filters.get("query", "")), "", "VIEW ALL left search text behind")
	assert_eq(int(filters.get("page", 0)), 1, "VIEW ALL left the page off one")
	assert_true((filters.get("focus", {}) as Dictionary).is_empty(),
		"VIEW ALL left a focus highlight behind")
	LeagueStatsActions.press(screen, "statstab:overview")
	assert_true(LeagueStatsActions.press(screen, "statscard:view_all:season_records"),
		"the season records VIEW ALL door did not fire")
	assert_eq(str(filters["tab"]), "matchdays",
		"VIEW ALL on season records did not open matchdays and records")
	assert_true(LeagueStatsActions.press(screen, "statstab:overview"),
		"the overview tab did not reopen")
	assert_true(LeagueStatsActions.press(screen, "statscard:view_all:best_xi"),
		"the best XI VIEW ALL door did not fire")
	assert_eq(str(filters["tab"]), "matchdays", "VIEW ALL on best XI did not open records")


func test_card_rows_register_hold_zones_and_stars() -> void:
	var scorer := _seed_season()
	var screen := _screen()
	var context := {"interests": [_clubs(1)[0]], "player_interests": [scorer]}
	var view := _view(screen, context)
	var overview: Dictionary = view["overview"]
	var rated := {}
	for raw in overview["cards"]:
		if str((raw as Dictionary)["id"]) == "top_scorers":
			rated = raw
	assert_false(rated.is_empty(), "the season overview missed its top scorers card")
	var starred := 0
	for raw in rated["rows"]:
		if bool((raw as Dictionary).get("starred", false)):
			starred += 1
	assert_true(starred >= 1, "a starred player was not marked gold")
	var items := _open(DESKTOP, view)
	var rows := _card_rows(items, "top_scorers")
	assert_true(rows.size() > 0, "the top scorers card rendered no rows")
	var row_rect: Rect2 = (rows[0] as Dictionary)["rect"]
	var zone: Dictionary = sheet.names.entity_at(row_rect.get_center())
	assert_eq(str(zone.get("kind", "")), "player", "a player card row missed its hold zone")
	assert_eq(str(zone.get("id", "")), str((rows[0] as Dictionary)["row"]["id"]),
		"a player hold zone held the wrong player")
	var clubs := _card_rows(items, "in_form_clubs")
	assert_true(clubs.size() > 0, "the in-form clubs card rendered no rows")
	var club_rect: Rect2 = (clubs[0] as Dictionary)["rect"]
	var club_zone: Dictionary = sheet.names.entity_at(club_rect.get_center())
	assert_eq(str(club_zone.get("kind", "")), "club", "a club card row missed its hold zone")


func test_overview_layout_keeps_cards_on_the_responsive_grid() -> void:
	var screen := _screen()
	var view := _view(screen)
	var expected := [[DESKTOP, 3], [LAPTOP, 2], [PHONE, 1]]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var band: Array = []
		for pair in expected:
			var vp: Vector2 = pair[0]
			var items := _open(vp, view)
			var cards := _of_kind(items, "card")
			assert_eq(cards.size(), 6, "the overview grid lost a card at %s" % vp)
			var tops := {}
			for raw in cards:
				var rect: Rect2 = (raw as Dictionary)["rect"]
				assert_gte(rect.position.x, MARGIN - 0.01, "a card ran off the left margin")
				assert_lte(rect.end.x, vp.x - MARGIN + 0.01, "a card ran off the right margin")
				if not tops.has(rect.position.y):
					tops[rect.position.y] = 0
				tops[rect.position.y] = int(tops[rect.position.y]) + 1
			var cols := 0
			for count in tops.values():
				cols = maxi(cols, int(count))
			assert_eq(cols, int(pair[1]), "the overview chose the wrong columns at %s" % vp)
			for raw in cards:
				var card: Dictionary = (raw as Dictionary)["card"]
				var box: Rect2 = (raw as Dictionary)["rect"]
				for row in _card_rows(items, str(card.get("id", ""))):
					var row_rect: Rect2 = (row as Dictionary)["rect"]
					assert_true(box.encloses(row_rect), "a card row left its card at %s" % vp)
				var door := _item(items, str(card.get("view_all", "")))
				assert_false(door.is_empty(), "a card lost its VIEW ALL door at %s" % vp)
				assert_true(box.encloses(door["rect"] as Rect2),
					"a VIEW ALL button left its card at %s" % vp)
			band.append(_of_kind(items, "card")[0]["rect"].position.x)
		seen.append(band)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the overview grid columns moved with display density")


func test_compact_bar_is_one_row_desktop_and_stacks_on_phone() -> void:
	var screen := _screen()
	var view := _view(screen)
	var wide := _open(DESKTOP, view)
	var pills := _of_kind(wide, "chip")
	var stepper := _of_kind(wide, "stepper")
	assert_eq(stepper.size(), 1, "the desktop scope bar lost its stepper")
	var prev_arrow: Rect2 = _item(wide, "statscycle:-1")["rect"]
	var next_arrow: Rect2 = _item(wide, "statscycle:1")["rect"]
	var step_rect: Rect2 = (stepper[0] as Dictionary)["rect"]
	assert_almost_eq(prev_arrow.end.x + LeagueStatsBar.STEP_GAP, step_rect.position.x, 0.01,
		"the left scope arrow left a gap before the scope name")
	assert_almost_eq(next_arrow.position.x, step_rect.end.x + LeagueStatsBar.STEP_GAP, 0.01,
		"the right scope arrow drifted away from the scope name")
	var pill_y: float = (pills[0] as Dictionary)["rect"].position.y
	assert_eq((stepper[0] as Dictionary)["rect"].position.y, pill_y,
		"the desktop stepper dropped off the scope row")
	var status := _of_kind(wide, "status")
	assert_eq(status.size(), 1, "the overview lost its season status readout")
	assert_eq((status[0] as Dictionary)["rect"].position.y, pill_y,
		"the desktop status readout dropped off the scope row")
	assert_lte((status[0] as Dictionary)["rect"].end.x, DESKTOP.x - MARGIN + 0.01,
		"the status readout ran off the right margin")
	var phone_view := _view(_screen(true))
	var narrow := _open(PHONE, phone_view)
	var narrow_pills := _of_kind(narrow, "chip")
	var narrow_step := _of_kind(narrow, "stepper")
	assert_eq(narrow_step.size(), 1, "the phone scope bar lost its stepper")
	assert_true((narrow_step[0] as Dictionary)["rect"].position.y > (narrow_pills[0] as Dictionary)["rect"].end.y,
		"the phone stepper did not drop below the scope pills")
	for raw in narrow:
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		if kind in ["choice", "chip", "field", "door", "cardrow"]:
			var rect: Rect2 = item["rect"]
			assert_gte(rect.size.y, 44.0 - 0.01,
				"a touch %s target fell under forty-four units" % kind)
		assert_lte((item["rect"] as Rect2).end.x, PHONE.x - MARGIN + 0.01,
			"an item ran off the phone right margin")


func test_tab_switch_and_view_all_scroll_to_the_top() -> void:
	var screen := _screen()
	var body := FakeBody.new()
	screen.body = body
	_view(screen)
	LeagueStatsActions.press(screen, "statstab:players")
	assert_almost_eq(body.scrolled, 0.0, 0.01, "tab switching did not scroll back to the top")
	body.scrolled = 99.0
	LeagueStatsActions.press(screen, "statstab:overview")
	body.scrolled = 99.0
	LeagueStatsActions.press(screen, "statscard:view_all:top_rated")
	assert_almost_eq(body.scrolled, 0.0, 0.01, "VIEW ALL did not scroll back to the top")


func test_overview_pager_turns_pages_and_resets_scroll() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:explorer")
	assert_true(LeagueStatsActions.press(screen, "statskind:players"),
		"the explorer players switch did not fire")
	var view := _view(screen)
	assert_gt(int(view.get("hub_total_pages", 0)), 1,
		"the explorer player cohort did not fill more than one page")
	var items := _open(DESKTOP, view)
	assert_false(_item(items, "statspage:1").is_empty(), "explorer drew no NEXT pager")
	var body := FakeBody.new()
	screen.body = body
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the explorer NEXT pager button did not fire")
	view = _view(screen)
	assert_eq(int(view.get("hub_page", 0)), 1, "explorer NEXT did not turn to page two")
	assert_eq(int((filters["explorer"] as Dictionary).get("page", 0)), 1,
		"explorer paging did not store its page")
	assert_almost_eq(body.scrolled, 0.0, 0.01, "explorer paging did not scroll back to the top")


func test_pager_covers_every_paged_tab_and_ignores_non_paged_tabs() -> void:
	var screen := _screen()
	_view(screen)
	assert_false(LeagueStatsActions.press(screen, "statspage:1"),
		"overview should not page")
	LeagueStatsActions.press(screen, "statstab:clubs")
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the clubs tab should page")
	LeagueStatsActions.press(screen, "statstab:players")
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the players tab should page")
	LeagueStatsActions.press(screen, "statstab:explorer")
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the explorer clubs tab should page")
	assert_true(LeagueStatsActions.press(screen, "statskind:players"),
		"the explorer players switch did not fire")
	assert_true(LeagueStatsActions.press(screen, "statspage:1"),
		"the explorer players tab should page")


func test_overview_view_all_buttons_anchor_to_equal_height_card_bottoms() -> void:
	var screen := _screen()
	var view := _view(screen)
	var overview: Dictionary = view["overview"]
	var cards_model: Array = overview["cards"]
	cards_model[0]["rows"] = (cards_model[0]["rows"] as Array).slice(0, 1)
	var items := _open(DESKTOP, view)
	var cards := _of_kind(items, "card")
	assert_eq(cards.size(), 6, "the overview grid lost a card")
	var door_line := -1.0
	for raw in cards.slice(0, 3):
		var item: Dictionary = raw
		var card: Dictionary = item["card"]
		var box: Rect2 = item["rect"]
		var door := _item(items, str(card.get("view_all", "")))
		assert_false(door.is_empty(), "a card lost its VIEW ALL door")
		var door_rect: Rect2 = door["rect"]
		assert_almost_eq(door_rect.end.y, box.end.y - LeagueStatsOverviewLayout.CARD_PAD,
			0.01, "a VIEW ALL door sat off the bottom of its card")
		if door_line < 0.0:
			door_line = door_rect.end.y
		assert_almost_eq(door_rect.end.y, door_line, 0.01,
			"equal-height cards did not share a VIEW ALL line")
		for row in _card_rows(items, str(card.get("id", ""))):
			assert_false((row["rect"] as Rect2).intersects(door_rect),
				"a card door overlapped its rows")


func test_tab_bar_fits_one_row_from_six_forty_and_wraps_below() -> void:
	var screen := _screen()
	var view := _view(screen)
	var wide := _open(Vector2(640, 800), view)
	var wide_tabs := _of_kind(wide, "choice")
	var wide_rows := {}
	for raw in wide_tabs:
		wide_rows[(raw as Dictionary)["rect"].position.y] = true
	assert_eq(wide_rows.size(), 1, "the tab bar wrapped at six-forty design units")
	var phone := _open(PHONE, view)
	var phone_tabs := _of_kind(phone, "choice")
	var tops := {}
	for raw in phone_tabs:
		var rect: Rect2 = (raw as Dictionary)["rect"]
		tops[rect.position.y] = int(tops.get(rect.position.y, 0)) + 1
	var counts: Array = tops.values()
	counts.sort()
	assert_eq(counts, [2, 3], "the phone tab bar did not wrap three plus two")
	assert_eq(str(_item(phone, "statstab:records")["label"]), "RECORDS",
		"the phone tab bar did not shorten matchdays and records")


func test_players_search_drops_to_a_second_row_below_nine_sixty() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:players")
	var view := _view(screen)
	var wide := _open(DESKTOP, view)
	var wide_query: Rect2 = _item(wide, "statsquery")["rect"]
	var wide_pill: Rect2 = (_of_kind(wide, "chip")[0] as Dictionary)["rect"]
	assert_eq(wide_query.position.y, wide_pill.position.y,
		"the desktop players search did not share the scope row")
	var mid := _open(Vector2(900, 700), view)
	var mid_query: Rect2 = _item(mid, "statsquery")["rect"]
	var mid_pill: Rect2 = (_of_kind(mid, "chip")[0] as Dictionary)["rect"]
	assert_true(mid_query.position.y > mid_pill.end.y,
		"the players search did not drop below the scope row under nine-sixty")
	assert_gte(mid_query.size.x, 300.0, "the dropped search field collapsed in width")
	assert_true(LeagueStatsActions.press(screen, "statsscope:world"),
		"the world scope did not apply on players")
	view = _view(screen)
	var world := _open(DESKTOP, view)
	assert_true(_item(world, "statscycle:1").is_empty()
		and _item(world, "statscycle:-1").is_empty(),
		"the world scope kept a scope stepper")
	assert_false(filters.has("scope_id") and str(filters["scope_id"]) != "",
		"the world scope kept a scope choice")


func test_overview_notes_unavailable_save_and_empty_cards() -> void:
	var screen := _screen()
	var view := _view(screen)
	var overview: Dictionary = view["overview"]
	overview["cards"][0]["rows"] = []
	overview["cards"] = [(overview["cards"] as Array)[0]]
	var items := _open(DESKTOP, view)
	assert_eq(_of_kind(items, "card").size(), 1, "an empty card collapsed away")
	assert_true(_of_kind(items, "note").any(func(raw: Dictionary) -> bool:
		return str(raw.get("label", "")) == LeagueStatsOverviewLayout.EMPTY_NOTE),
		"an empty card lost its muted note")
	assert_true(_item(items, "statscard:view_all:" + str(overview["cards"][0]["id"])).is_empty(),
		"an empty card kept its VIEW ALL door")
	overview["available"] = false
	overview["cards"] = []
	var missing := _open(DESKTOP, view)
	assert_eq(_of_kind(missing, "card").size(), 0, "an unavailable save still drew cards")
	assert_true(_of_kind(missing, "note").any(func(raw: Dictionary) -> bool:
		return str(raw.get("label", "")) == LeagueStatsOverviewLayout.UNAVAILABLE),
		"an unavailable save lost its full-width note")


func test_explorer_switches_kind_and_keeps_its_own_state() -> void:
	var screen := _screen()
	var filters: Dictionary = screen.state.stats_filter
	LeagueStatsActions.press(screen, "statstab:explorer")
	assert_eq(str(filters["tab"]), "explorer", "the explorer tab did not open")
	var view := _view(screen)
	assert_eq(str(view.get("hub_kind", "")), "clubs", "explorer did not open on club rows")
	assert_eq(str(view.get("hub_scope", "")), "continent",
		"explorer clubs did not open on the catalog continent default")
	var items := _open(DESKTOP, view)
	assert_false(_item(items, "statskind:clubs").is_empty(), "explorer lost its clubs switch")
	assert_false(_item(items, "statskind:players").is_empty(), "explorer lost its players switch")
	assert_true(LeagueStatsActions.press(screen, "statskind:players"),
		"the explorer players switch did not fire")
	view = _view(screen)
	assert_eq(str(view.get("hub_kind", "")), "players", "explorer did not switch to players")
	assert_eq(str(view.get("hub_scope", "")), "league",
		"explorer players did not take the players catalog default scope")
	assert_eq(str(filters.get("player_metric", "")), "player.overall",
		"explorer players did not default to overall")


func test_overview_finance_cards_keep_formatted_values() -> void:
	var screen := _screen()
	var view := _view(screen)
	var items := _open(DESKTOP, view)
	var rich := _card_rows(items, "richest_clubs")
	assert_false(rich.is_empty(), "the day-one richest clubs card listed no rows")
	var cash_top: Dictionary = (StatHubClubs.finances(StatMetrics.LEAGUE, PL, "cash", 1)["rows"] as Array)[0]
	assert_eq(str(((rich[0] as Dictionary)["row"] as Dictionary).get("value", "")),
		StatMetricCatalog.format("club.cash", float((cash_top as Dictionary).get("cash", 0.0))),
		"the richest clubs card lost its formatted cash value")
	var wages := _card_rows(items, "highest_wage_bills")
	assert_false(wages.is_empty(), "the day-one highest wage bills card listed no rows")
	var bill_top: Dictionary = (StatHubClubs.finances(StatMetrics.LEAGUE, PL, "wage_bill", 1)["rows"] as Array)[0]
	assert_eq(str(((wages[0] as Dictionary)["row"] as Dictionary).get("value", "")),
		StatMetricCatalog.format("club.wage_bill",
			float((bill_top as Dictionary).get("wage_bill", 0.0))),
		"the highest wage bills card lost its formatted wage value")
	_seed_season()
	view = _view(screen)
	items = _open(DESKTOP, view)
	var spend := _card_rows(items, "transfer_spend")
	assert_false(spend.is_empty(), "the season transfer spend card listed no rows")
	var spend_top: Dictionary = (StatHubClubs.finances(StatMetrics.LEAGUE, PL, "transfer_spend", 1)["rows"] as Array)[0]
	assert_eq(str(((spend[0] as Dictionary)["row"] as Dictionary).get("value", "")),
		StatMetricCatalog.format("club.transfer_spend",
			float((spend_top as Dictionary).get("transfer_spend", 0.0))),
		"the transfer spend card lost its formatted money value")
