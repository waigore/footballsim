extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_news_ui")
var CACHE_DIR := TestScratch.dir("cache_news_ui")
var PREFS := TestScratch.file("test_league_news_ui.cfg")

var opened: Array = []
var game = null
var pristine_ready := false


func before_all() -> void:
	assert_true(TestNewsFixture.build(SAVE_DIR, CACHE_DIR, "_news_ui_pristine"),
		"the news UI pristine was not built")
	pristine_ready = true
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game.menus.shell.prefs_path = PREFS
	game.menus.open_menu()


func after_all() -> void:
	if game != null:
		if game.menus.league != null:
			game.menus.league.close()
			game.menus.league.detach_season()
		game.queue_free()
		await get_tree().process_frame
	for season in opened:
		season.close()
	opened.clear()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))


func screen():
	return game.menus.league.screen


func panel():
	return screen().panel


func vp() -> Vector2:
	return screen().design_vp()


func press(p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p * game.menus.shell.ui_scale
		game._input(ev)
	LeagueBusy.tick(screen())
	LeagueBusy.run_to_end(screen())


func press_id(id: String) -> void:
	for item in screen().buttons:
		if str(item["id"]) == id:
			press((item["rect"] as Rect2).get_center())
			return
	assert_true(false, "no button %s on screen %s" % [id, screen().mode])


func open_panel() -> void:
	if panel().target < 0.5:
		panel().open()
		panel().settle()
		screen().refresh()


func press_nav(id: String) -> void:
	open_panel()
	panel().settle()
	var list: Array = panel().items()
	for i in range(list.size()):
		if str(list[i]["id"]) == id:
			press(panel().item_rect(vp(), i).get_center())
			panel().settle()
			return
	assert_true(false, "no panel door %s" % id)


func _fresh(name: String):
	assert_true(pristine_ready, "the news UI pristine was never snapped")
	var previous = game.menus.league.season
	var season = TestSeasonMint.restore(SAVE_DIR, name, TestSeasonMint.PRISTINE, previous)
	assert_not_null(season, "%s was not restored: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	game.menus.league.show_season(season)
	LeagueNewsFilters.reset(screen().state)
	screen().state.news_article_id = 0
	screen().state.news_return = {}
	assert_eq(screen().mode, "hub", "%s did not open the hub" % name)
	return season


func _day(season, offset: int = 0) -> String:
	var today := str(season.save.current_date())
	if offset == 0:
		return today
	var parts := GregorianDate.parse(today)
	var ymd := GregorianDate.add_days(int(parts["year"]), int(parts["month"]),
		int(parts["day"]), offset, 1, 9999)
	return GregorianDate.iso(int(ymd[0]), int(ymd[1]), int(ymd[2]))


func _state():
	return screen().state


func _follow_club(club_id: String) -> void:
	var save = game.menus.league.season.save
	save.ensure_open()
	PLDatabase.execute("INSERT OR IGNORE INTO league_interest (club_id) VALUES (?);", [club_id])


func _ingest(season, dedupe: String, kind: String, category: String, date: String,
		clubs: Array = [], competition: String = "", saga_key: String = "",
		extra: Dictionary = {}) -> int:
	var facts: Dictionary = NewsIngestFacts.blank()
	facts["club_id"] = str(clubs[0]) if not clubs.is_empty() else ""
	if clubs.size() > 1:
		facts["from_club_id"] = str(clubs[0])
		facts["club_id"] = str(clubs[1])
	if competition != "":
		facts["competition_id"] = competition
	facts = NewsIngestFacts.seal(facts, category, kind, date)
	for key in extra.keys():
		if _stage_key(key):
			facts[key] = str(extra[key])
		else:
			facts[key] = int(extra[key]) if str(extra[key]).is_valid_int() else str(extra[key])
	var id: int = NewsStore.ingest({
		"date": date, "category": category, "kind": kind, "saga_key": saga_key,
		"ref_kind": "club" if not clubs.is_empty() else "", "ref_id": str(clubs[0]) if not clubs.is_empty() else "",
		"facts": facts, "visual_kind": category, "dedupe": dedupe,
	}, season.save)
	assert_true(id > 0, "the helper news ingest failed for %s" % dedupe)
	return id


func _stage_key(key: String) -> bool:
	return key in ["war_id", "deal_id", "fixture_id"]


func test_the_hub_view_composes_sections_counts_and_filters() -> void:
	var season = _fresh("News View")
	var date := _day(season)
	_follow_club("C-A")
	var lead := _ingest(season, "nv|lead", "cup_final", "competitions", date, ["C-A"])
	var signed := _ingest(season, "nv|signed", "signed", "transfers", date, ["C-A"])
	var injury := _ingest(season, "nv|injury", "injury", "players", date, ["C-A"])
	var world := _ingest(season, "nv|world", "signed", "transfers", date, ["C-B"])
	var state = _state()
	var view: Dictionary = LeagueNewsHubView.build(screen(), state, season)
	assert_eq(int(view["unread"]), 3, "the hub view reported unread %d" % int(view["unread"]))
	assert_eq(int(screen().state.news_unread), 3, "the hub view handed unread to the screen state")
	assert_eq(int(view["count"]), 4, "the hub count was wrong")
	assert_eq(int((view["hero"] as Dictionary).get("article", {}).get("id", 0)), lead,
		"the hub lead was not the highest importance story")
	assert_eq((view["top"] as Array).size(), 3, "the hub top grid lost stories")
	assert_eq((view["latest"] as Array).size(), 0, "the hub latest carried the wrong remainder")
	assert_eq(str(view["lens"]), "world", "the hub lens defaulted wrongly")
	assert_eq(str(view["category"]), "", "the hub category defaulted wrongly")
	assert_eq(str(view["competition_label"]), "", "the hub competition label was set")
	assert_eq(str(view["club_label"]), "", "the hub club label was set")
	assert_true(str(view["day_label"]) != "", "the hub lost the day label")
	assert_true(str(view["caption"]) != "", "the hub lost the caption")
	var followed: Dictionary = state.news_filter.duplicate(true)
	followed["lens"] = "following"
	state.news_filter = followed
	var only: Dictionary = LeagueNewsHubView.build(screen(), state, season)
	assert_eq(int(only["count"]), 3, "the following lens kept world stories")
	state.news_filter = {"lens": "world", "category": "players", "competition_id": "",
		"club_id": "", "player_id": "", "pick": "", "query": ""}
	var players: Dictionary = LeagueNewsHubView.build(screen(), state, season)
	assert_eq(int(players["count"]), 1, "the players category filter missed")
	var hit := 0
	if not (players["hero"] as Dictionary).is_empty():
		hit = int(players["hero"]["article"]["id"])
	elif (players["top"] as Array).size() > 0:
		hit = int(players["top"][0]["article"]["id"])
	assert_eq(hit, injury, "the players category filter matched the wrong story")
	assert_ne(world, lead, "the helper ingests collided")
	assert_ne(signed, 0, "the helper ingest returned an empty id")


func test_the_article_view_reads_key_facts_timeline_and_actions() -> void:
	var season = _fresh("News Article")
	var date := _day(season)
	_follow_club("C-A")
	var first := _ingest(season, "na|1", "rumour", "transfers", date,
		["C-A"], "PL", "saga-a")
	var second := _ingest(season, "na|2", "signed", "transfers", _day(season, 1),
		["C-A"], "PL", "saga-a", {"war_id": "W-9", "deal_id": "D-3",
		"fixture_id": "F-7", "player_id": "P-1"})
	var state = _state()
	state.news_article_id = second
	var view: Dictionary = LeagueNewsArticleView.build(screen(), state, season)
	assert_false(bool(view.get("missing", true)), "the reader view reported a missing story")
	assert_eq(str(view["date"]), _day(season, 1), "the reader lost the story date")
	assert_true(str(view["caption"]).begins_with("TRANSFERS"), "the reader caption missed the category")
	var copy: Dictionary = view["copy"]
	assert_true(str(copy.get("headline", "")) != "", "the reader lost the headline")
	assert_true((copy.get("body", []) as Array).size() > 0, "the reader lost its paragraphs")
	assert_true((copy.get("key_facts", []) as Array).size() > 0, "the reader lost its key facts")
	var timeline: Array = copy.get("timeline", [])
	assert_eq(timeline.size(), 2, "the reader saga timeline lost stages")
	assert_true(bool(timeline[1].get("current", false)), "the timeline current stage was wrong")
	var ids: Array = []
	for action in view["actions"]:
		ids.append(str(action["id"]))
	for want in ["war:W-9", "deal:D-3", "match:F-7", "club:C-A", "player:P-1", "comp:PL"]:
		assert_true(ids.has(want), "the reader missed action %s: %s" % [want, str(ids)])
	var sheet := LeagueNewsArticleSheet.new()
	var layout: Array = sheet.layout(Vector2(900, 1800), view)
	var related_at := -1
	var action_at := -1
	for index in range(layout.size()):
		var item: Dictionary = layout[index]
		var id := str(item.get("id", ""))
		if related_at < 0 and str(item.get("kind", "")) == "news_row":
			related_at = index
		if action_at < 0 and id == "war:W-9":
			action_at = index
	assert_gt(related_at, -1, "the reader laid out no related coverage")
	assert_gt(action_at, -1, "the reader laid out no action buttons")
	assert_lt(related_at, action_at, "related coverage must sit above the action buttons")
	assert_ne(first, second, "the saga helper ingests collided")


func test_the_hub_view_has_plain_empty_and_picker_copies() -> void:
	var season = _fresh("News Empty")
	var state = _state()
	var world: Dictionary = LeagueNewsHubView.build(null, state, season)
	assert_true(bool(world["empty"]), "a quiet hub was not empty")
	assert_eq(str(world["empty_note"]), LeagueNewsHubView.WORLD_EMPTY,
		"the world empty copy was wrong")
	state.news_filter["lens"] = "following"
	var no_follow: Dictionary = LeagueNewsHubView.build(null, state, season)
	assert_eq(str(no_follow["empty_note"]), LeagueNewsHubView.FOLLOWING_EMPTY,
		"the follow-first empty copy was wrong")
	assert_eq(str(no_follow["empty_button"]), "nav:interest",
		"the follow-first empty button was wrong")
	_follow_club("C-A")
	var with_follow: Dictionary = LeagueNewsHubView.build(null, state, season)
	assert_eq(str(with_follow["empty_note"]), LeagueNewsHubView.FOLLOWING_NO_ROWS,
		"the following empty copy was wrong")
	state.news_filter["category"] = "transfers"
	var filtered: Dictionary = LeagueNewsHubView.build(null, state, season)
	assert_eq(str(filtered["empty_note"]), LeagueNewsHubView.FILTERS_EMPTY,
		"the filtered empty copy was wrong")
	assert_eq(str(filtered["empty_button"]), "news:clear", "the filtered empty button was wrong")
	state.news_filter["pick"] = "competition"
	var picking: Dictionary = LeagueNewsHubView.build(null, state, season)
	assert_eq(str(picking["pick"]), "competition", "the competition picker state was dropped")
	assert_gt((picking["picker_options"] as Array).size(), 0,
		"the competition picker listed no competitions")


func test_the_hub_sheet_lays_out_chips_cards_rows_and_picker() -> void:
	var season = _fresh("News Sheet")
	var date := _day(season)
	_follow_club("C-A")
	_ingest(season, "ns|lead", "cup_final", "competitions", date, ["C-A"])
	for i in range(10):
		_ingest(season, "ns|c%d" % i, "signed", "transfers", date, ["C-A"])
	var state = _state()
	var view: Dictionary = LeagueNewsHubView.build(null, state, season)
	var sheet := LeagueNewsHubSheet.new()
	var items: Array = sheet.layout(Vector2(900, 1400), view)
	var kinds := {}
	var ids: Array = []
	for raw in items:
		var item: Dictionary = raw
		kinds[str(item.get("kind", ""))] = true
		ids.append(str(item.get("id", "")))
	for want in ["chip", "news_hero", "news_card", "news_row", "button"]:
		assert_true(kinds.has(want), "the hub sheet missed a %s item" % want)
	assert_true(ids.has("continue"), "the hub sheet lost CONTINUE")
	assert_true(ids.has("back"), "the hub sheet lost BACK")
	assert_true(ids.has("news:lens:following"), "the hub sheet lost the lens filter chip")
	state.news_filter["pick"] = "competition"
	var picking: Dictionary = LeagueNewsHubView.build(null, state, season)
	var pick_items: Array = sheet.layout(Vector2(900, 1400), picking)
	var has_field := false
	for raw in pick_items:
		var item: Dictionary = raw
		if str(item.get("id", "")) == "news:pick:query":
			assert_eq(str(item.get("kind", "")), "field", "the picker lost its query field")
			has_field = true
	assert_true(has_field, "the picker did not open")


func test_the_picker_search_field_takes_focus_and_text() -> void:
	var season = _fresh("News Picker Focus")
	var date := _day(season)
	_ingest(season, "nf|1", "signed", "transfers", date, ["C-A"], "PL")
	press_nav("nav:news")
	LeagueNewsDoors.press(screen(), "news:pick:competition")
	var rect := LeagueFieldFocus.field_rect(screen(), LeagueFieldFocus.NEWS_PICK)
	assert_gt(rect.size.y, 0.0, "the picker filter has no rect to take focus on")
	LeagueFieldFocus.press(screen(), LeagueFieldFocus.NEWS_PICK)
	assert_eq(str(screen().focus.kind), LeagueFieldFocus.NEWS_PICK,
		"the picker filter did not take focus")
	assert_true(LeagueDoors.text_key(screen(), 0, "P".unicode_at(0)),
		"the picker did not take a typed letter")
	assert_eq(str(screen().state.news_filter.get("query", "")), "p",
		"the typed letter did not reach the filter")
	assert_true(LeagueDoors.key(screen(), KEY_BACKSPACE),
		"the picker did not take a backspace")
	assert_eq(str(screen().state.news_filter.get("query", "")), "",
		"the backspace did not reach the filter")
	screen().focus.blur()
	LeagueNewsDoors.press(screen(), "news:pick:close")
	assert_eq(LeagueFieldFocus.field_rect(screen(), LeagueFieldFocus.NEWS_PICK), Rect2(),
		"the filter kept a rect outside the picker")


func test_the_news_board_renders_its_item_kinds() -> void:
	var season = _fresh("News Board")
	var date := _day(season)
	_follow_club("C-A")
	var one := _ingest(season, "nb|1", "rumour", "transfers", date,
		["C-A"], "PL", "saga-b")
	var two := _ingest(season, "nb|2", "signed", "transfers", _day(season, 1),
		["C-A"], "PL", "saga-b")
	for i in range(9):
		_ingest(season, "nb|t%d" % i, "signed", "transfers", date, ["C-A"])
	var state = _state()
	var hub_view: Dictionary = LeagueNewsHubView.build(null, state, season)
	var hub_sheet := LeagueNewsHubSheet.new()
	var hub_items: Array = hub_sheet.layout(Vector2(900, 1600), hub_view)
	state.news_article_id = two
	var reader_view: Dictionary = LeagueNewsArticleView.build(null, state, season)
	var reader_sheet := LeagueNewsArticleSheet.new()
	var reader_items: Array = reader_sheet.layout(Vector2(900, 1600), reader_view)
	var reader_kinds := {}
	for raw in reader_items:
		var item: Dictionary = raw
		reader_kinds[str(item.get("kind", ""))] = true
	for want in ["news_reader", "news_title", "news_deck", "news_para", "news_fact",
			"news_stage", "button"]:
		assert_true(reader_kinds.has(want), "the reader sheet missed a %s item" % want)
	var board := NewsBoard.new()
	add_child(board)
	board.touch = false
	board.settle(hub_items, Vector2(900, 1600))
	assert_gt(board.get_child_count(), 0, "the news board rendered no controls")
	var saw_on := false
	var saw_off := false
	for child in board.get_children():
		if not (child is Panel) or not str(child.name).begins_with("Chip"):
			continue
		var chip := child as Panel
		var label := chip.get_node_or_null("Text") as Label
		if label == null or not chip.visible:
			continue
		var ink: Color = label.get_theme_color("font_color")
		if ink.is_equal_approx(UiTheme.color(&"ink")):
			saw_on = true
		else:
			assert_true(ink.is_equal_approx(UiTheme.color(&"text")),
				"an idle news filter chip stayed muted")
			saw_off = true
	assert_true(saw_on and saw_off, "the news board missed selected or idle chips")
	board.settle(reader_items, Vector2(900, 1600))
	assert_gt(board.get_child_count(), 0, "the news board lost its reader controls")
	board.queue_free()
	assert_ne(one, two, "the board helper ingests collided")


func test_the_drawer_opens_news_hub_and_articles_and_keeps_filter() -> void:
	var season = _fresh("News Flow")
	var date := _day(season)
	_follow_club("C-A")
	var lead := _ingest(season, "nf|1", "cup_final", "competitions", date, ["C-A"])
	var second := _ingest(season, "nf|2", "signed", "transfers", date, ["C-A"])
	_ingest(season, "nf|3", "injury", "players", date, ["C-A"])
	open_panel()
	assert_eq(str(panel().items()[1]["id"]), "nav:news", "the NEWS drawer row moved")
	press_nav("nav:news")
	assert_eq(screen().mode, "news_hub",
		"the drawer NEWS row did not open the hub")
	assert_eq(int(screen().state.news_unread), 3, "the hub did not count unread")
	assert_eq(int(panel().news_unread), 3, "the drawer badge was not applied")
	LeagueNewsDoors.press(screen(), "news:cat:transfers")
	assert_eq(str(screen().state.news_filter["category"]), "transfers",
		"the category chip missed")
	var open_id := ""
	for item in screen().buttons:
		if str(item["id"]).begins_with("news:open:"):
			open_id = str(item["id"])
	assert_true(open_id != "", "the hub carried no story door")
	assert_eq(int(open_id.trim_prefix("news:open:")), second,
		"the filtered hub opened the wrong story")
	press_id(open_id)
	assert_eq(screen().mode, "news_article",
		"the story door did not open the reader")
	assert_eq(int(screen().state.news_article_id), second, "the reader lost the article id")
	assert_eq(int(NewsQuery.article(season.save, second).get("article", {}).get("viewed", 0)), 1,
		"opening the story did not mark it read")
	assert_eq(int(screen().state.news_unread), 2, "the badge did not drop after reading")
	press_id("back")
	assert_eq(screen().mode, "news_hub", "BACK from the reader left the hub")
	assert_eq(str(screen().state.news_filter["category"]), "transfers",
		"BACK from the reader lost the category filter")
	assert_ne(lead, second, "the flow helper ingests collided")


func test_the_hub_picker_closes_on_back_and_picks_an_entity() -> void:
	var season = _fresh("News Picker")
	var date := _day(season)
	_follow_club("C-A")
	_ingest(season, "np|1", "signed", "transfers", date, ["C-A"], "PL")
	_ingest(season, "np|2", "signed", "transfers", date, ["C-A"], "SL")
	press_nav("nav:news")
	LeagueNewsDoors.press(screen(), "news:pick:competition")
	var view: Dictionary = screen().current_view()
	assert_eq(str(view.get("pick", "")), "competition",
		"the competition picker did not open")
	assert_gt((view.get("picker_options", []) as Array).size(), 0,
		"the picker listed no competitions")
	screen().click("back")
	LeagueBusy.tick(screen())
	LeagueBusy.run_to_end(screen())
	assert_eq(str(screen().state.news_filter.get("pick", "")), "",
		"BACK did not close the picker")
	assert_eq(screen().mode, "news_hub",
		"BACK from the picker left the hub")
	LeagueNewsDoors.press(screen(), "news:pick:competition")
	LeagueNewsDoors.press(screen(), "news:pick:item:PL")
	assert_eq(str(screen().state.news_filter["competition_id"]), "PL",
		"picking a competition missed")
	assert_eq(str(screen().state.news_filter["pick"]), "",
		"picking did not close the picker")
	assert_eq(int(screen().current_view().get("count", -1)), 1,
		"the competition filter kept other stories")
	LeagueNewsDoors.press(screen(), "news:clear")
	assert_eq(str(screen().state.news_filter["competition_id"]), "",
		"CLEAR FILTERS missed")
	assert_eq(int(screen().current_view().get("count", -1)), 2,
		"CLEAR FILTERS did not restore stories")


func test_the_badge_counts_and_caps() -> void:
	assert_eq(LeagueNewsFilters.text(0), "", "zero unread should stay hidden")
	assert_eq(LeagueNewsFilters.text(5), "5", "the badge count was wrong")
	assert_eq(LeagueNewsFilters.text(99), "99", "the badge top count was wrong")
	assert_eq(LeagueNewsFilters.text(100), "99+", "the badge did not cap at 99+")


func test_the_continue_on_hub_marks_followed_alerts_read() -> void:
	var season = _fresh("News Continue")
	var date := _day(season)
	_follow_club("C-A")
	_ingest(season, "nc|1", "signed", "transfers", date, ["C-A"])
	press_nav("nav:news")
	assert_eq(int(screen().state.news_unread), 1, "the hub did not count unread before CONTINUE")
	season.finishing = true
	LeagueSeasonAdvanceFlow.continue_day(screen())
	assert_eq(NewsQuery.unread_followed_count(season.save, date), 0,
		"CONTINUE on the hub left followed alerts unread")
	assert_eq(int(screen().state.news_unread), 0, "CONTINUE did not refresh the drawer badge")
	assert_eq(screen().mode, "news_hub", "CONTINUE on the hub moved the surface")


func test_the_news_filters_normalise_and_describe_entities() -> void:
	var season = _fresh("News Filters")
	var state = _state()
	LeagueNewsFilters.merge(state, {"lens": "following", "category": "all",
		"competition_id": "PL", "club_id": "C-A", "player_id": "P-1",
		"pick": "club", "query": "ars", "other": "x"})
	var filter: Dictionary = state.news_filter
	assert_eq(str(filter["lens"]), "following", "the following lens was lost")
	assert_eq(str(filter["category"]), "", "the all category did not clear")
	assert_eq(str(filter["competition_id"]), "PL", "the competition filter was lost")
	assert_eq(str(filter["club_id"]), "C-A", "the club filter was lost")
	assert_eq(str(filter["player_id"]), "P-1", "the player filter was lost")
	assert_eq(str(filter["pick"]), "club", "the picker was lost")
	assert_eq(str(filter["query"]), "ars", "the picker query was lost")
	assert_false(filter.has("other"), "an unknown filter key was kept")
	LeagueNewsFilters.merge(state, {"lens": "bogus", "category": "transfers",
		"competition_id": "", "club_id": "", "player_id": "", "pick": "", "query": ""})
	filter = state.news_filter
	assert_eq(str(filter["lens"]), "world", "a bogus lens escaped normalisation")
	assert_eq(str(filter["category"]), "transfers", "the category merge failed")
	assert_eq(str(filter["club_id"]), "", "an empty club overwrote the default")
	LeagueNewsFilters.reset(state)
	assert_eq(JSON.stringify(state.news_filter), JSON.stringify(LeagueNewsFilters.DEFAULT),
		"reset did not restore the default filter")
	assert_eq(LeagueNewsFilters.category_of({"category": "transfers"}), "transfers",
		"a known category was rejected")
	assert_eq(LeagueNewsFilters.category_of({"category": "all"}), "", "all was treated as a category")
	assert_eq(LeagueNewsFilters.category_of({"category": "bogus"}), "", "a bogus category passed")
	assert_true(LeagueNewsFilters.has_entity({"competition_id": "PL"}), "a competition entity was missed")
	assert_true(LeagueNewsFilters.has_entity({"club_id": "C-A"}), "a club entity was missed")
	assert_true(LeagueNewsFilters.has_entity({"player_id": "P-1"}), "a player entity was missed")
	assert_false(LeagueNewsFilters.has_entity(LeagueNewsFilters.DEFAULT), "no entity counted as one")
	var entity: Dictionary = LeagueNewsFilters.entity_of({"competition_id": "PL",
		"club_id": "C-A", "player_id": "P-1"})
	assert_eq(str(entity["kind"]), "competition", "competition did not win the entity order")
	assert_eq(str(entity["id"]), "PL", "the competition entity id was wrong")
	entity = LeagueNewsFilters.entity_of({"club_id": "C-A", "player_id": "P-1"})
	assert_eq(str(entity["kind"]), "club", "the club entity did not follow competition")
	assert_eq(str(entity["id"]), "C-A", "the club entity id was wrong")
	entity = LeagueNewsFilters.entity_of({"player_id": "P-1"})
	assert_eq(str(entity["kind"]), "player", "the player entity was missed")
	entity = LeagueNewsFilters.entity_of({})
	assert_eq(str(entity["kind"]), "", "an empty filter counted as an entity")
	assert_ne(season, null, "the season was not restored")


func test_the_news_doors_handle_filters_pickers_and_hub_deep_links() -> void:
	var season = _fresh("News Doors")
	_ingest(season, "nd|1", "signed", "transfers", _day(season), ["C-A"], "PL")
	press_nav("nav:news")
	var state = _state()
	assert_true(LeagueNewsDoors.press(screen(), "news:lens:following"), "the following lens door failed")
	assert_eq(str(state.news_filter["lens"]), "following", "the following lens did not store")
	assert_false(LeagueNewsDoors.press(screen(), "news:lens:following"),
		"the same lens door reported a change")
	assert_true(LeagueNewsDoors.press(screen(), "news:lens:world"), "the world lens door failed")
	assert_false(LeagueNewsDoors.press(screen(), "news:lens:world"), "the same world lens reported a change")
	assert_true(LeagueNewsDoors.press(screen(), "news:cat:transfers"), "the transfers category door failed")
	assert_eq(str(state.news_filter["category"]), "transfers", "the category did not store")
	assert_false(LeagueNewsDoors.press(screen(), "news:cat:transfers"),
		"the same category reported a change")
	assert_true(LeagueNewsDoors.press(screen(), "news:cat:all"), "the all category door failed")
	assert_eq(str(state.news_filter["category"]), "", "all did not clear the category")
	assert_false(LeagueNewsDoors.press(screen(), "news:cat:all"), "the same all category changed")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:competition"),
		"the competition picker did not open")
	assert_eq(str(state.news_filter["pick"]), "competition", "the competition pick was not stored")
	assert_false(LeagueNewsDoors.press(screen(), "news:pick:bogus"), "a bogus picker opened")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:competition"),
		"the competition picker did not toggle off")
	assert_eq(str(state.news_filter["pick"]), "", "the picker did not clear")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:club"), "the club picker did not open")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:item:C-A"), "picking a club failed")
	assert_eq(str(state.news_filter["club_id"]), "C-A", "the picked club was not stored")
	assert_eq(str(state.news_filter["pick"]), "", "picking a club left the picker open")
	assert_false(LeagueNewsDoors.press(screen(), "news:pick:item:C-A"),
		"a pick item landed with no picker open")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:competition"),
		"the competition picker did not reopen")
	assert_false(LeagueNewsDoors.press(screen(), "news:pick:item:"), "an empty pick id was accepted")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:item:PL"), "picking a competition failed")
	assert_eq(str(state.news_filter["competition_id"]), "PL", "the picked competition was not stored")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:competition"),
		"the competition picker did not reopen after pick")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:all"), "picking all competitions failed")
	assert_eq(str(state.news_filter["competition_id"]), "", "ALL left the competition filter")
	assert_eq(str(state.news_filter["pick"]), "", "ALL left the picker open")
	assert_false(LeagueNewsDoors.press(screen(), "news:pick:all"), "ALL changed an empty filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:club"), "the club picker did not reopen")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:item:C-A"), "picking a club failed again")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:club"), "the club picker did not reopen")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:all"), "picking all clubs failed")
	assert_eq(str(state.news_filter["club_id"]), "", "ALL left the club filter")
	state.news_filter["query"] = "ars"
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:all"), "ALL did not clear the query")
	assert_eq(str(state.news_filter["query"]), "", "ALL left the picker query")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:club"), "the club picker did not reopen again")
	assert_true(LeagueNewsDoors.press(screen(), "news:pick:close"), "closing the picker failed")
	assert_eq(str(state.news_filter["pick"]), "", "closing the picker left it open")
	assert_false(LeagueNewsDoors.press(screen(), "news:pick:close"), "closing an empty picker changed")
	assert_false(LeagueNewsDoors.press(screen(), "news:clear:player"), "clearing no player changed")
	state.news_filter["player_id"] = "P-1"
	assert_true(LeagueNewsDoors.press(screen(), "news:clear:player"), "clearing the player failed")
	assert_eq(str(state.news_filter["player_id"]), "", "the player filter was not cleared")
	state.news_filter["competition_id"] = "PL"
	state.news_filter["club_id"] = "C-A"
	state.news_filter["player_id"] = "P-1"
	state.news_filter["pick"] = "club"
	state.news_filter["query"] = "ars"
	assert_true(LeagueNewsDoors.press(screen(), "news:clear"), "clearing all filters failed")
	assert_eq(str(state.news_filter["club_id"]), "", "CLEAR left the club filter")
	assert_eq(str(state.news_filter["player_id"]), "", "CLEAR left the player filter")
	assert_eq(str(state.news_filter["pick"]), "", "CLEAR left the picker open")
	assert_eq(str(state.news_filter["query"]), "", "CLEAR left the query")
	assert_false(LeagueNewsDoors.press(screen(), "news:clear"), "CLEAR changed an empty filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:open-hub:following"), "the following deep link failed")
	assert_eq(str(state.news_filter["lens"]), "following", "the following deep link lost its filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:open-hub:transfers"), "the transfers deep link failed")
	assert_eq(str(state.news_filter["category"]), "transfers", "the transfers deep link lost its filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:open-hub:club:C-A"), "the club deep link failed")
	assert_eq(str(state.news_filter["club_id"]), "C-A", "the club deep link lost its filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:open-hub:player:P-1"), "the player deep link failed")
	assert_eq(str(state.news_filter["player_id"]), "P-1", "the player deep link lost its filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:open-hub:competition:PL"),
		"the competition deep link failed")
	assert_eq(str(state.news_filter["competition_id"]), "PL", "the competition deep link lost its filter")
	assert_true(LeagueNewsDoors.press(screen(), "news:open-hub:unknown"), "the plain hub link failed")
	assert_eq(str(state.news_filter["competition_id"]), "", "the plain hub link kept a filter")
	assert_false(LeagueNewsDoors.press(screen(), "news:open:0"), "a zero article id opened")
	assert_false(LeagueNewsDoors.press(screen(), "news:open:x"), "a non-numeric article id opened")
	assert_eq(screen().mode, "news_hub", "an invalid article door left the hub")
	state.news_return = {}
	LeagueNewsDoors.leave_to_wiki(screen())
	assert_eq(screen().mode, "news_hub", "leaving with no wiki stash moved the hub")


func test_the_hub_picker_lists_clubs_and_labels_entities() -> void:
	var season = _fresh("News Labels")
	var state = _state()
	var player_id := str(PLDatabase.row(
		"SELECT id FROM player ORDER BY id LIMIT 1;").get("id", ""))
	assert_true(player_id != "", "the pristine held no player")
	state.news_filter["pick"] = "competition"
	state.news_filter["query"] = "zzzzzz"
	var view: Dictionary = LeagueNewsHubView.build(screen(), state, season)
	assert_eq((view["picker_options"] as Array).size(), 0, "a missing competition search matched")
	state.news_filter["query"] = ""
	view = LeagueNewsHubView.build(screen(), state, season)
	var options: Array = view["picker_options"]
	assert_gt(options.size(), 0, "the competition picker listed no competitions")
	assert_true(str(options[0].get("id", "")) != "", "a competition option lost its id")
	state.news_filter["pick"] = "club"
	state.news_filter["query"] = "a"
	view = LeagueNewsHubView.build(screen(), state, season)
	var clubs: Array = view["picker_options"]
	assert_gt(clubs.size(), 0, "the club picker listed no clubs")
	assert_true(str(clubs[0].get("label", "")).contains("·"), "a club option lost its abbreviation")
	state.news_filter["query"] = "zzzzzz"
	view = LeagueNewsHubView.build(screen(), state, season)
	assert_eq((view["picker_options"] as Array).size(), 0, "a missing club search matched")
	state.news_filter["pick"] = ""
	state.news_filter["competition_id"] = "PL"
	state.news_filter["club_id"] = "ENG-ARS1"
	state.news_filter["player_id"] = player_id
	screen().touch = true
	view = LeagueNewsHubView.build(screen(), state, season)
	assert_true(bool(view["touch"]), "the touch flag was dropped")
	assert_true(str(view["competition_label"]) != "", "the competition label was empty")
	assert_true(str(view["club_label"]) != "", "the club label was empty")
	assert_true(str(view["player_label"]) != "", "the player label was empty")
	state.news_filter["club_id"] = "NOPE"
	state.news_filter["competition_id"] = "NOPE"
	view = LeagueNewsHubView.build(screen(), state, season)
	assert_eq(str(view["club_label"]), "NOPE", "a club with no abbreviation did not fall back to its id")
	assert_eq(str(view["competition_label"]), "NOPE",
		"a competition with no row did not fall back to its id")
	screen().touch = false


func test_the_article_view_and_sheet_handle_a_missing_story() -> void:
	var season = _fresh("News Missing")
	var state = _state()
	state.news_article_id = 999999
	var view: Dictionary = LeagueNewsArticleView.build(screen(), state, season)
	assert_true(bool(view.get("missing", false)), "a missing story was not reported")
	assert_eq((view.get("actions", []) as Array).size(), 0, "a missing story carried actions")
	var sheet := LeagueNewsArticleSheet.new()
	var items: Array = sheet.layout(Vector2(360, 1200), view)
	assert_gt(items.size(), 0, "the missing story sheet rendered nothing")
	state.news_article_id = 0
	var zero: Dictionary = LeagueNewsArticleView.build(null, state, season)
	assert_true(bool(zero.get("missing", false)), "a zero article id was not missing")
	var date := _day(season)
	_follow_club("C-A")
	var story := _ingest(season, "nm|1", "signed", "transfers", date, ["C-A"], "PL")
	state.news_article_id = story
	var reader: Dictionary = LeagueNewsArticleView.build(null, state, season)
	assert_false(bool(reader.get("missing", true)), "a real story was reported missing")
	var narrow: Array = sheet.layout(Vector2(360, 1600), reader)
	assert_gt(narrow.size(), 0, "the narrow reader sheet rendered nothing")
