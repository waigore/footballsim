extends GdToolsTest


const DATE := "2026-08-20"
const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)

var BODY_CACHE := TestScratch.dir("cache_test_ui_body_board")


func before_all() -> void:
	PLDatabase.cache_dir = BODY_CACHE
	TestScratch.clear(BODY_CACHE)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(BODY_CACHE)


func _war_view() -> Dictionary:
	return {
		"empty": false, "war_id": "war:body:1", "date": DATE, "state": MarketWars.OPEN,
		"player_id": "body-player", "player_name": "Body Player", "closes_on": "2026-08-31",
		"opens_on": DATE, "can_act": true, "touch": false, "ask": 8_000_000,
		"seller_id": "ENG-LIV1", "seller_name": "Liverpool", "seller_country": "ENG",
		"total": 2, "bids": [
			{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
				"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 7_000_000,
				"score": 0.9, "lead": true, "live": true, "weight": 1.0},
			{"id": "bid:b", "state": MarketWars.WITHDRAWN, "buyer_name": "Buyer B",
				"buyer_id": "ESP-RMA1", "buyer_country": "ESP", "fee": 5_000_000,
				"score": 0.3, "live": false, "weight": 0.2},
		],
		"top": [
			{"id": "bid:a", "state": MarketWars.ACTIVE, "buyer_name": "Buyer A",
				"buyer_id": "ENG-ARS1", "buyer_country": "ENG", "fee": 7_000_000,
				"score": 0.9, "lead": true, "live": true, "weight": 1.0},
			{"id": "bid:b", "state": MarketWars.WITHDRAWN, "buyer_name": "Buyer B",
				"buyer_id": "ESP-RMA1", "buyer_country": "ESP", "fee": 5_000_000,
				"score": 0.3, "live": false, "weight": 0.2},
		],
		"rest": [],
		"timeline": [{"date": DATE, "kind": "open", "detail": ""},
			{"date": DATE, "kind": "raise", "detail": "up"}],
	}


func _market_row_kinds(items: Array) -> Dictionary:
	var kinds := {}
	for item in items:
		kinds[str(item.get("kind", ""))] = true
	return kinds


func test_the_market_sheets_render_their_bodies_as_controls() -> void:
	for sheet in [LeagueTransferSheet.new(), LeagueDealSheet.new(), LeagueWarSheet.new(),
			LeagueNewsSheet.new(), LeagueCupDrawSheet.new()]:
		assert_false(sheet.has_method("draw_body"), "%s still paints a body" % sheet)
		assert_true(sheet.has_method("body_board"), "%s lost its Control board" % sheet)
		assert_true(sheet.body_board() is Control, "%s did not hand back a Control tree" % sheet)


func test_the_war_body_settles_its_rows_into_controls() -> void:
	var view := _war_view()
	var vp := Vector2(1280, 800)
	var sheet := LeagueWarSheet.new()
	var items: Array = sheet.layout(vp, view)
	var kinds := _market_row_kinds(items)
	assert_true(kinds.has("bubble"), "the war layout lost its bid bubbles")
	assert_true(kinds.has("seller"), "the war layout lost its seller card")
	assert_true(kinds.has("step"), "the war layout lost its timeline rows")
	var board := sheet.body_board()
	add_child(board)
	sheet.settle(items, vp)
	var cards := 0
	var steps := 0
	var bidder := false
	for child in board.get_children():
		if child is Panel and (child as Control).visible and (child as Control).has_node("Name"):
			cards += 1
			var name := (child as Control).get_node("Name") as Label
			if name != null and name.visible and name.text == "Buyer A":
				bidder = true
		if child is SheetRow and (child as Control).visible:
			steps += 1
	assert_eq(cards, 3, "the war body pooled the wrong number of cards")
	assert_gte(steps, 2, "the war body pooled no timeline rows")
	assert_true(bidder, "the war body lost the name of its first bidder")
	board.queue_free()


func test_the_transfer_body_pools_windows_rows_and_doors() -> void:
	var view := {
		"date": DATE, "touch": false, "clubs": [], "windows": [
			{"country": "England", "name": "England", "open": true, "closes_on": "2026-08-31",
				"opens_on": DATE},
		],
		"wars": [], "recent_wars": [], "loans": [], "news": [], "free_agents": [], "movers": [],
	}
	var vp := Vector2(1280, 800)
	var sheet := LeagueTransferSheet.new()
	var items: Array = sheet.layout(vp, view)
	var board := sheet.body_board()
	add_child(board)
	sheet.settle(items, vp)
	var rows := 0
	var open_line := ""
	for child in board.get_children():
		if child is SheetRow and (child as Control).visible:
			rows += 1
			var right := (child as Control).get_node("Right") as Label
			if right != null and right.visible and right.text.begins_with("OPEN"):
				open_line = right.text
	assert_gte(rows, 1, "the transfer body pooled no window row")
	assert_true(open_line != "", "an open window lost its closing line")
	board.queue_free()


func test_the_cup_draw_body_pools_pots_and_pairs() -> void:
	var view := {
		"name": "FA CUP", "date": DATE, "touch": false, "regional": false, "shown": 2,
		"round_name": "First round", "pairs": [
			{"pot": "NORTH", "home_name": "Arsenal", "away_name": "Chelsea"},
			{"pot": "SOUTH", "home_name": "Everton", "away_name": "Fulham"},
		],
	}
	var vp := Vector2(1280, 800)
	var sheet := LeagueCupDrawSheet.new()
	var items: Array = sheet.draw_layout(vp, view)
	var board := sheet.body_board()
	add_child(board)
	sheet.settle(items, vp)
	var pairs := 0
	var settled := false
	for child in board.get_children():
		if child is SheetRow and (child as Control).visible:
			pairs += 1
		if child is Label and (child as Label).visible and \
				(child as Label).text.contains("SETTLED"):
			settled = true
	assert_eq(pairs, 2, "the cup draw body did not pool both pairs")
	assert_true(settled, "a settled draw lost its footer line")
	board.queue_free()


func test_the_hub_shows_its_hint_and_empty_state_without_painting() -> void:
	var sheet := LeagueSheet.new()
	assert_false(sheet.has_method("draw_hub_body"), "the hub body still paints")
	var items: Array = sheet.hub_layout(DESKTOP, {
		"plan": [], "can_suggest": false, "touch": false, "date": DATE,
	})
	var kinds := _market_row_kinds(items)
	assert_true(kinds.has("empty"), "an empty day lost its no-fixtures note")
	var strip := sheet.strip
	add_child(strip)
	strip.settle(items)
	var shown := ""
	var empty_rect := Rect2()
	for item in items:
		if str(item["kind"]) == "empty":
			empty_rect = item["rect"]
	for child in strip.get_children():
		if child is Label and (child as Label).visible and \
				(child as Label).text.contains("CONTINUE moves the clock"):
			shown = (child as Label).text
			assert_almost_eq((child as Label).position.x, empty_rect.position.x, 0.5,
				"the empty note left its lane")
			assert_between((child as Label).position.y, empty_rect.position.y - 4.0,
				empty_rect.end.y, "the empty note sits outside its lane")
	assert_true(shown != "", "the empty day drew no note")
	strip.queue_free()
	_hub_hint_sits_in_its_lane()


func _hub_hint_sits_in_its_lane() -> void:
	var sheet := LeagueSheet.new()
	var state := {"plan": [{"id": "f1", "status": "pending", "watched": 0,
		"home_name": "HOME", "away_name": "AWAY"}], "can_suggest": false, "touch": false}
	var items: Array = sheet.hub_layout(DESKTOP, state)
	var hint_rect := Rect2()
	for item in items:
		if str(item["kind"]) == "hint":
			hint_rect = item["rect"]
	assert_gt(hint_rect.size.y, 0.0, "the hub laid out no state line")
	var strip := sheet.strip
	add_child(strip)
	strip.settle(items)
	for child in strip.get_children():
		if child is Label and (child as Label).visible:
			assert_false((child as Label).text.contains("CLICK A GAME"),
				"the hub still tells the player to click a game")
	var watch := state.duplicate(true)
	watch["plan"] = [{"id": "f1", "status": "pending", "watched": 1,
		"home_name": "HOME", "away_name": "AWAY"}]
	var watched_items: Array = sheet.hub_layout(DESKTOP, watch)
	var watched_rect := Rect2()
	for item in watched_items:
		if str(item["kind"]) == "hint":
			watched_rect = item["rect"]
	assert_eq(watched_rect, hint_rect, "the state line moved when a watch was set")
	strip.settle(watched_items)
	var placed := false
	for child in strip.get_children():
		if child is Label and (child as Label).visible and \
				(child as Label).text.contains("CONTINUE OPENS"):
			assert_almost_eq((child as Label).position.x, watched_rect.position.x, 0.5,
				"the state line left the header strip")
			assert_between((child as Label).position.y, watched_rect.position.y - 4.0,
				watched_rect.end.y, "the state line sits off the strip it belongs to")
			placed = true
	assert_true(placed, "the CONTINUE line never reached the strip")
	strip.queue_free()


func _wizard_body(items: Array, vp: Vector2) -> LeagueBody:
	var body := LeagueBody.new()
	body.position = Vector2(0.0, LeagueChrome.HEADER)
	body.size = Vector2(vp.x, vp.y - LeagueChrome.HEADER)
	body.set_sheet(items, vp, true, 0.0)
	return body


func test_the_body_answers_doors_from_node_geometry() -> void:
	var vp := Vector2(913, 411)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"advance_mode": "fixture_days", "touch": true})
	var body := _wizard_body(items, vp)
	var doors: Array = body.doors()
	assert_gte(doors.size(), 4, "the wizard body registered no doors")
	for door in doors:
		var id := str(door["id"])
		var rect: Rect2 = door["rect"]
		var center := rect.get_center()
		var at := center
		if not bool(door.get("pinned", false)):
			body.scroll_to(clampf(center.y - body.position.y - body.size.y * 0.5,
				0.0, body.max_scroll()))
			at = Vector2(center.x, center.y - body.scroll)
		assert_eq(body.hit(at), id,
			"%s%s cannot be reached at %s" % ["pinned " if bool(door.get("pinned", false)) else "",
				id, at])
	body.free()


func test_the_door_pool_answers_its_own_geometry() -> void:
	var pool := LeagueDoorPool.new()
	add_child(pool)
	var origin := Vector2(0.0, LeagueChrome.HEADER)
	pool.settle([{"id": "row", "rect": Rect2(10.0, 70.0, 120.0, 30.0)}],
		[{"id": "back", "rect": Rect2(10.0, 8.0, 60.0, 30.0)}], origin)
	pool.sync(20.0, 0.0, LeagueChrome.HEADER)
	assert_eq(pool.entries(origin).size(), 2, "the pool lost a door")
	var window := Rect2(Vector2.ZERO, Vector2(913.0, 353.0))
	assert_eq(pool.hit(Vector2(20.0, -45.0), window), "back",
		"the pinned door moved with the scroll")
	assert_eq(pool.hit(Vector2(20.0, 0.0), window), "row",
		"the scrolling door left its layer")
	assert_eq(pool.hit(Vector2(20.0, 200.0), window), "", "a blank spot answered a door")
	pool.free()


func test_the_door_pool_clips_and_hides_its_tail() -> void:
	var pool := LeagueDoorPool.new()
	add_child(pool)
	var origin := Vector2(0.0, LeagueChrome.HEADER)
	pool.settle(
		[{"id": "a", "rect": Rect2(10.0, 70.0, 80.0, 24.0)},
			{"id": "b", "rect": Rect2(10.0, 100.0, 80.0, 24.0)}],
		[{"id": "pin", "rect": Rect2(10.0, 8.0, 60.0, 30.0)},
			{"id": "miss", "rect": Rect2(10.0, 8.0, 60.0, 30.0),
				"clip": Rect2(200.0, 200.0, 10.0, 10.0)},
			{"id": "trim", "rect": Rect2(0.0, 0.0, 80.0, 40.0),
				"clip": Rect2(10.0, 10.0, 40.0, 20.0)}],
		origin)
	assert_eq(pool.entries(origin).size(), 4, "clip miss or trim left the pool")
	pool.settle([{"id": "a", "rect": Rect2(10.0, 70.0, 80.0, 24.0)}],
		[{"id": "pin", "rect": Rect2(10.0, 8.0, 60.0, 30.0)}], origin)
	assert_eq(pool.entries(origin).size(), 2, "the hidden tail still answered")
	var window := Rect2(Vector2.ZERO, Vector2(913.0, 353.0))
	assert_eq(pool.hit(Vector2(20.0, -45.0), window), "pin", "the kept pin was lost")
	assert_eq(pool.hit(Vector2(40.0, 80.0), window), "a", "the kept row was lost")
	assert_eq(pool.hit(Vector2(-5.0, 80.0), window), "", "a press outside the window answered")
	pool.free()


func test_the_body_builds_its_scroll_cue_in_the_tree() -> void:
	var vp := Vector2(913, 411)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"advance_mode": "fixture_days", "touch": true})
	var body := LeagueBody.new()
	add_child(body)
	body.set_sheet(items, vp, true, 0.0)
	body.cue = true
	assert_true(body.get_node_or_null("ScrollCue") is LeagueScrollCue,
		"the body never built its scroll cue")
	assert_true(body.can_scroll(), "the clipped wizard does not scroll")
	assert_true(body.more_below(), "a clipped wizard drew no cue that it continues")
	body.layout_cue()
	var cue := body.get_node("ScrollCue") as LeagueScrollCue
	assert_true(cue.visible, "the scroll cue stayed hidden while more sits below")
	assert_gte(cue.get_child_count(), 6, "the cue never built its fade bands")
	body.scroll_to(body.max_scroll())
	body.layout_cue()
	assert_false(cue.visible, "the cue outlived the last row")
	body.free()


func test_a_frozen_body_answers_no_door() -> void:
	var vp := Vector2(913, 411)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"advance_mode": "fixture_days", "touch": true})
	var body := _wizard_body(items, vp)
	var doors: Array = body.doors()
	assert_gte(doors.size(), 1, "the wizard body registered no doors")
	var first: Dictionary = doors[0]
	var id := str(first["id"])
	var rect: Rect2 = first["rect"]
	body.frozen = true
	assert_eq(body.hit(rect.get_center()), "", "a frozen body still answered %s" % id)
	body.frozen = false
	body.scroll_to(0.0)
	assert_eq(body.hit(Vector2(rect.get_center().x, rect.get_center().y - body.scroll)), id,
		"an unfrozen body lost %s" % id)
	body.free()


func test_the_pick_sheet_settles_its_filter_and_appoint_rows() -> void:
	var view := {
		"date": DATE, "touch": false, "club_id": "ENG-DUMMY", "club_name": "Dummy FC",
		"query": "",
		"shortlist": [{"manager_id": "MGR-1", "name": "A. One", "fit": 0.9, "blocked": false}],
		"unemployed": [{"manager_id": "MGR-2", "name": "B. Two", "line": "REP 60"}],
		"employed": [{"manager_id": "MGR-3", "name": "C. Three", "club_id": "ENG-X",
			"club_name": "Ex FC"}],
	}
	var vp := Vector2(1280, 800)
	var sheet := LeagueJobPickSheet.new()
	var items: Array = sheet.layout(vp, view)
	var kinds := _market_row_kinds(items)
	assert_true(kinds.has("field"), "the picker lost its filter item")
	assert_true(kinds.has("market_row"), "the picker lost its rows")
	var board := sheet.body_board()
	add_child(board)
	sheet.settle(items, vp)
	var rows := 0
	var filter := false
	var appoints := 0
	for child in board.get_children():
		if child is SheetRow and (child as Control).visible:
			var left_leaf := (child as Control).get_node("Left") as Label
			if left_leaf != null and left_leaf.visible \
					and left_leaf.text.begins_with("C. Three"):
				rows += 1
		if child is Panel and (child as Panel).visible and child.name.begins_with("Field"):
			filter = true
	var left := ""
	for item in items:
		if str(item.get("id", "")).begins_with("jappoint:"):
			appoints += 1
		if str(item.get("kind", "")) == "market_row":
			left = str((item.get("row", {}) as Dictionary).get("headline", ""))
	assert_true(filter, "the picker drew no filter field")
	assert_gte(rows, 1, "the picker drew no employed row")
	assert_gte(appoints, 3, "the picker offered too few APPOINT doors")
	assert_ne(left, "", "the picker lost its row headlines")
	board.queue_free()


func test_a_sheet_row_places_its_two_leaves() -> void:
	var row := SheetRow.new()
	add_child(row)
	row.show_row(Rect2(24.0, 40.0, 400.0, 34.0), "Buyer A", "7.0M", {"body": true})
	assert_eq((row.get_node("Left") as Label).text, "Buyer A", "the row lost its left leaf")
	assert_eq((row.get_node("Right") as Label).text, "7.0M", "the row lost its right leaf")
	assert_true((row.get_node("Right") as Label).visible, "the right leaf was hidden")
	row.show_row(Rect2(24.0, 40.0, 400.0, 34.0), "Buyer A", "", {"body": false})
	assert_false((row.get_node("Right") as Label).visible, "an empty right leaf stayed visible")
	row.queue_free()


func test_a_frameless_sheet_row_uses_the_empty_stylebox() -> void:
	var row := SheetRow.new()
	add_child(row)
	row.show_row(Rect2(24.0, 40.0, 400.0, 34.0), "Buyer A", "7.0M", {"body": true})
	assert_true(row.get_theme_stylebox("panel") is StyleBoxFlat,
		"a body row lost its framed plate")
	assert_gte((row.get_node("Left") as Label).position.x, 8.0,
		"a framed row pressed its text against the border")
	row.show_row(Rect2(24.0, 40.0, 400.0, 34.0), "2026-07-03  OPENED", "Liverpool",
		{"body": false})
	assert_true(row.get_theme_stylebox("panel") is StyleBoxEmpty,
		"a frameless row kept a visible panel")
	assert_almost_eq((row.get_node("Left") as Label).position.x, 0.0, 0.01,
		"a frameless row gained an inner inset")
	row.show_row(Rect2(24.0, 40.0, 400.0, 34.0), "Buyer A", "7.0M",
		{"body": true, "left_ink": UiTheme.color(&"gold")})
	assert_true(row.get_theme_stylebox("panel") is StyleBoxFlat,
		"a reused row lost its framed plate")
	row.show_row(Rect2(24.0, 40.0, 400.0, 34.0), "Pinned", "", {"body": false,
		"left_ink": UiTheme.color(&"gold")})
	assert_true(row.get_theme_stylebox("panel") is StyleBoxEmpty,
		"a pinned frameless row kept a visible panel")
	assert_eq((row.get_node("Left") as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "a pinned frameless row lost its gold ink")
	assert_true(SheetRow.empty_panel_style() is StyleBoxEmpty,
		"the themed empty panel style stopped being empty")
	UiTheme.use_path_for_tests("res://ui/themes/absent.tres")
	assert_true(SheetRow.empty_panel_style() is StyleBoxEmpty,
		"the frameless row fallback lost its empty stylebox")
	UiTheme.reset_for_tests()
	row.queue_free()


func test_market_rows_use_frameless_panels_and_framed_insets() -> void:
	var row := SheetRow.new()
	add_child(row)
	var cases := [
		{"kind": "step", "item": {"row": {"date": DATE, "kind": "open", "detail": ""}}},
		{"kind": "term", "item": {"label": "CLUB", "value": "Liverpool"}},
		{"kind": "check", "item": {"row": {"name": "club", "ok": true, "code": "ok",
			"detail": "fine", "warning": false}}},
		{"kind": "check", "item": {"row": {"name": "permit", "ok": true, "code": "permit",
			"detail": "warning", "warning": true}}},
	]
	for entry in cases:
		MarketBoardRows.paint(row, Rect2(24.0, 40.0, 400.0, 34.0), str(entry["kind"]),
			entry["item"])
		assert_true(row.get_theme_stylebox("panel") is StyleBoxEmpty,
			"a %s row kept a visible panel" % str(entry["kind"]))
		assert_almost_eq((row.get_node("Left") as Label).position.x, 0.0, 0.01,
			"a %s row gained an inner inset" % str(entry["kind"]))
	MarketBoardRows.paint(row, Rect2(24.0, 40.0, 400.0, 34.0), "check",
		{"row": {"name": "club", "ok": false, "code": "not_at_club", "detail": ""}})
	assert_true(row.get_theme_stylebox("panel") is StyleBoxFlat,
		"a failing check lost its framed callout")
	assert_gte((row.get_node("Left") as Label).position.x, 8.0,
		"a failing check callout pressed its text against the border")
	row.queue_free()


func test_a_scrolling_body_leaves_bottom_padding_below_its_last_item() -> void:
	var vp := Vector2(913, 411)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"advance_mode": "fixture_days", "touch": true})
	var body := _wizard_body(items, vp)
	var last_bottom := LeagueBody.TOP
	for item in items:
		if LeagueBody.pins(item):
			continue
		var rect: Rect2 = item["rect"]
		last_bottom = maxf(last_bottom, rect.end.y)
	body.scroll_to(body.max_scroll())
	assert_almost_eq(last_bottom - body.scroll,
		body.position.y + body.size.y - 56.0 - 24.0, 0.01,
		"the scrolled last item lacks the exact bottom gap")
	body.free()
	var short_body := LeagueBody.new()
	var short_items := [{"id": "only", "rect": Rect2(24.0, LeagueBody.TOP + 10.0, 200.0, 40.0)}]
	short_body.set_sheet(short_items, Vector2(1280, 720), true, 0.0)
	assert_eq(short_body.max_scroll(), 0.0, "a short sheet started scrolling")
	short_body.free()


func test_a_short_or_exact_fit_sheet_does_not_scroll_or_pad() -> void:
	var vp := Vector2(1280, 720)
	var raw := vp.y - LeagueChrome.HEADER - 56.0
	var body := LeagueBody.new()
	var items := [{"id": "only", "rect": Rect2(24.0, LeagueChrome.HEADER, 200.0, raw)}]
	body.set_sheet(items, vp, true, 0.0)
	assert_almost_eq(body.content_height, raw, 0.01, "an exact-fit sheet added trailing pad")
	assert_eq(body.max_scroll(), 0.0, "an exact-fit sheet started scrolling")
	body.free()
	var short_body := LeagueBody.new()
	var short_items := [{"id": "only", "rect": Rect2(24.0, LeagueChrome.HEADER + 10.0, 200.0, 40.0)}]
	short_body.set_sheet(short_items, vp, true, 0.0)
	assert_almost_eq(short_body.content_height, 50.0, 0.01, "a short sheet added trailing pad")
	assert_eq(short_body.max_scroll(), 0.0, "a short sheet started scrolling")
	short_body.free()


func test_horizontal_overflow_leaves_one_exact_gap_and_a_fitting_edge_does_not_scroll() -> void:
	var vp := Vector2(500.0, 900.0)
	var right := 700.0
	var body := LeagueBody.new()
	body.set_sheet([{"id": "wide", "rect": Rect2(24.0, LeagueChrome.HEADER, right - 24.0, 40.0)}],
		vp, true, 0.0)
	assert_gt(body.max_hscroll(), 0.0, "a wide row did not offer a sideways pan")
	assert_almost_eq(body.content_width - right, 24.0, 0.01,
		"the wide sheet did not leave exactly one horizontal end gap")
	body.hscroll_to(body.max_hscroll())
	assert_almost_eq(right - body.hscroll, body.size.x - 24.0, 0.01,
		"the pan did not reveal the full 24-unit right gap")
	body.free()
	var near := LeagueBody.new()
	var edge := vp.x - 24.0
	near.set_sheet([{"id": "near", "rect": Rect2(24.0, LeagueChrome.HEADER, edge - 24.0, 40.0)}],
		vp, true, 0.0)
	assert_eq(near.max_hscroll(), 0.0, "a fitting right edge falsely scrolled sideways")
	assert_almost_eq(near.content_width, edge, 0.01, "a fitting right edge gained trailing pad")
	near.free()


func test_more_below_hides_at_the_padded_end_and_overflow_keeps_one_gap() -> void:
	var vp := Vector2(913, 411)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"advance_mode": "fixture_days", "touch": true})
	var body := _wizard_body(items, vp)
	body.cue = true
	var raw := LeagueBody.TOP
	for item in items:
		if LeagueBody.pins(item):
			continue
		raw = maxf(raw, (item["rect"] as Rect2).end.y)
	raw -= LeagueBody.TOP
	assert_almost_eq(body.content_height - raw, 56.0 + 24.0, 0.01,
		"an overflowing sheet stacked or lost its trailing gap")
	assert_true(body.more_below(), "the overflowing sheet hid MORE BELOW at the top")
	body.scroll_to(body.max_scroll())
	assert_false(body.more_below(), "MORE BELOW survived the padded end")
	body.free()


func test_the_scroll_cue_centres_across_a_wide_sheet_above_the_reserved_band() -> void:
	var vp := Vector2(1600, 900)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"regions_closed": ["south_america", "asia_oceania"]})
	var body := _wizard_body(items, vp)
	add_child(body)
	body.cue = true
	assert_true(body.can_scroll(), "the wide wizard does not overflow a 900-unit sheet")
	body.layout_cue()
	var cue := body.get_node("ScrollCue") as LeagueScrollCue
	assert_true(cue.visible, "the wide wizard drew no cue that it continues")
	assert_almost_eq(cue.position.x, 0.0, 0.01, "the scroll cue left the left edge")
	assert_almost_eq(cue.size.x, vp.x, 0.01, "the scroll cue did not span the viewport width")
	assert_gte(body._band_reserve, 56.0, "the reserved bottom band shrank")
	assert_almost_eq(cue.size.y, body.size.y - body._band_reserve, 0.01,
		"the scroll cue crossed the reserved bottom band")
	var rule := cue.get_node("Rule") as ColorRect
	assert_almost_eq(rule.position.x + rule.size.x * 0.5, vp.x * 0.5, 0.01,
		"the scroll cue rule left the centre")
	var label := cue.get_node("Label") as Label
	assert_eq(label.text, "MORE BELOW", "the cue lost its label")
	assert_almost_eq(label.size.x, vp.x, 0.01, "the cue label did not span the viewport")
	body.free()


func test_the_body_shows_edge_cues_only_while_more_content_waits() -> void:
	var vp := Vector2(1280.0, 720.0)
	var body := LeagueBody.new()
	add_child(body)
	body.position = Vector2(0.0, LeagueChrome.HEADER)
	body.set_sheet([
		{"id": "", "kind": "extent", "rect": Rect2(24.0, 100.0, 2200.0, 0.0)},
	], vp, true, 32.0)
	body.layout_cue()
	assert_gt(body.max_hscroll(), 0.0, "the fixture does not overflow sideways")
	var cues := body._edge_cues
	assert_true(cues.visible, "the edge cues did not show")
	assert_false((cues._left_glyph as Label).visible, "a left cue showed at the start")
	assert_true((cues._right_glyph as Label).visible, "a right cue did not show at the start")
	body.pan_by(Vector2(body.max_hscroll() * 0.5, 0.0))
	assert_true((cues._left_glyph as Label).visible, "a left cue did not show mid-way")
	assert_true((cues._right_glyph as Label).visible, "a right cue did not show mid-way")
	body.pan_by(Vector2(body.max_hscroll(), 0.0))
	assert_true((cues._left_glyph as Label).visible, "a left cue did not show at the end")
	assert_false((cues._right_glyph as Label).visible, "a right cue showed at the end")
	body.set_sheet([
		{"id": "", "kind": "extent", "rect": Rect2(24.0, 100.0, 400.0, 0.0)},
	], vp, true, 32.0)
	body.layout_cue()
	assert_false(cues.visible, "edge cues stayed when every item fits")
	body.queue_free()
