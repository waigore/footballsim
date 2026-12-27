extends GdToolsTest


var wiki: Control = null

func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_screen")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	wiki = Control.new()
	wiki.set_script(load("res://scripts/ui/wiki_screen.gd"))
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wiki)
	await get_tree().process_frame
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")

func after_all() -> void:
	if is_instance_valid(wiki):
		wiki.queue_free()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_the_sheet_opens_on_the_league() -> void:
	assert_true(wiki.is_open(), "the sheet did not open")
	assert_eq(str(wiki.current()["page"]), "league", "the sheet did not land on the league")
	assert_eq(str(wiki.page_data["title"]), "PREMIER LEAGUE", "the league page did not render")
	assert_gte(wiki.body.rows().size(), 20, "the league page laid out no rows")

func test_a_tap_on_a_table_row_opens_that_club() -> void:
	wiki.open(WikiModel.LEAGUE, "")
	var row: Dictionary = _first_data_row()
	var target: Dictionary = row["target"]
	assert_eq(str(target["page"]), "team", "the league table does not link to clubs")
	var point: Vector2 = wiki.body.position + row["rect"].position + Vector2(20.0, 8.0)
	assert_true(wiki.tap(point), "the tap did not hit a row")
	assert_eq(wiki.stack.size(), 2, "the club page was not pushed")
	assert_eq(str(wiki.current()["id"]), str(target["id"]), "the wrong club opened")
	assert_eq(str(wiki.page_data["title"]), str(PLRepositoryCatalogue.shared().club(str(target["id"]))["name"]).to_upper(), "the club page did not render")

func test_a_club_row_opens_a_player_and_back_returns() -> void:
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	var player_row: Dictionary = _row_with_target("player")
	assert_false(player_row.is_empty(), "the squad has no player links")
	var point: Vector2 = wiki.body.position + player_row["rect"].position + Vector2(20.0, 8.0)
	assert_true(wiki.tap(point), "the squad row did not open a player")
	assert_eq(str(wiki.current()["page"]), "player", "a squad row did not open a player page")
	assert_eq(wiki.stack.size(), 2, "the player page was not pushed")
	assert_eq(wiki.crumb_pages().size(), 1, "the club should be one crumb back")
	wiki.key(KEY_ESCAPE)
	assert_eq(str(wiki.current()["page"]), "team", "escape did not walk back to the club")
	assert_eq(wiki.stack.size(), 1, "the back step popped too far")
	wiki.key(KEY_ESCAPE)
	assert_false(wiki.is_open(), "escape at the root did not close the sheet")

func test_crumbs_walk_back_to_an_earlier_page() -> void:
	wiki.open(WikiModel.LEAGUE, "")
	wiki.push(WikiModel.TEAM, "ENG-MUN1")
	wiki.push(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	assert_eq(wiki.stack.size(), 3, "the stack did not grow")
	assert_eq(wiki.crumb_pages().size(), 2, "both earlier pages should be crumbs")
	wiki.click("crumb:1")
	assert_eq(wiki.stack.size(), 2, "the club crumb did not truncate the stack")
	assert_eq(str(wiki.current()["page"]), "team", "the crumb walked to the wrong page")
	wiki.click("crumb:0")
	assert_eq(wiki.stack.size(), 1, "the league crumb did not truncate the stack")
	assert_eq(str(wiki.current()["page"]), "league", "the crumb walked to the wrong page")

func test_rows_inside_a_page_stay_inside_the_viewport() -> void:
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	var vp: Vector2 = wiki.design_vp()
	var box: Rect2 = WikiHeader.body_for(wiki)
	assert_gte(box.position.y, 60.0, "the body starts inside the header")
	assert_lte(box.end.y, vp.y, "the body runs off the bottom")
	assert_lte(box.end.x, vp.x, "the body runs off the right edge")
	var row: Dictionary = wiki.body.rows()[0]
	assert_gte((row["rect"] as Rect2).size.x, 100.0, "rows have no width")

func test_scrolling_clamps_to_the_content() -> void:


	var body := WikiBody.new()
	body.size = Vector2(800.0, 360.0)
	body.set_page(WikiModel.page(WikiModel.TEAM, "ENG-MUN1"), true)
	assert_gt(body.max_scroll(), 0.0, "a club page should scroll in a phone window")
	body.scroll_by(-100000.0)
	assert_eq(body.scroll, 0.0, "scrolling above the top did not clamp")
	body.scroll_by(100000.0)
	assert_almost_eq(body.scroll, body.max_scroll(), 0.5, "scrolling past the end did not clamp")
	body.free()
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	wiki.key(KEY_DOWN)
	assert_lte(wiki.body.scroll, wiki.body.max_scroll(), "the key scrolled past the end")

func test_a_bad_target_is_ignored() -> void:
	wiki.open(WikiModel.LEAGUE, "")
	wiki.push(WikiModel.PLAYER, TestSquad.none())
	assert_eq(wiki.stack.size(), 1, "a missing player was pushed onto the stack")
	wiki.push(WikiModel.LEAGUE, "")
	assert_eq(wiki.stack.size(), 1, "a repeat page was pushed twice")

func test_the_back_door_and_the_close_door() -> void:
	var closed := [0]
	wiki.closed.connect(func(): closed[0] += 1)
	wiki.open(WikiModel.TEAM, "ENG-MCI1")
	await get_tree().process_frame
	var back_rect: Rect2 = Rect2()
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			back_rect = b["rect"]
	assert_gt(back_rect.size.x, 44.0, "the back door is too small to tap")
	assert_true(wiki.is_open(), "the sheet was not open before the back door")
	wiki.click("back")
	assert_false(wiki.is_open(), "back at the root did not close the sheet")
	assert_eq(closed[0], 1, "closing did not signal the host")
	wiki.open(WikiModel.LEAGUE, "")
	wiki.click("close")
	assert_false(wiki.is_open(), "the close door did not close the sheet")
	assert_eq(closed[0], 2, "the close door did not signal the host")

func test_a_phone_header_lays_its_doors_for_a_finger() -> void:
	var was: bool = wiki.touch
	wiki.touch = true
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	var back := Rect2()
	var close := Rect2()
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			back = b["rect"]
		elif str(b["id"]) == "close":
			close = b["rect"]
	assert_gte(back.size.y, UiChrome.TAP_H, "the phone's BACK is under a finger")
	assert_gte(close.size.y, UiChrome.TAP_H, "the phone's close door is under a finger")
	assert_lte(back.end.x, close.position.x, "the phone's header doors overlap")
	var band: Rect2 = WikiHeader.strip_band(Vector2(914.0, 411.0), true)
	assert_gte(band.position.x, back.end.x, "the competition strip overlaps BACK")
	assert_lte(band.end.x, close.position.x, "the competition strip overlaps the close door")
	assert_gte(band.size.y, UiChrome.TAP_H, "the competition strip is under a finger")
	wiki.touch = was


func test_a_phone_reading_starts_after_the_magnifier() -> void:
	var back := Rect2(24.0, WikiHeader.COMPACT_DOOR_Y, WikiHeader.DOOR_W, UiChrome.TAP_H)
	var vp := Vector2(913.0, 411.0)
	var door: Rect2 = SearchBand.door_rect(vp)
	assert_false(door == Rect2(), "the phone magnifier laid out no lane")
	assert_gte(WikiHeader.reading_left(vp, back), door.end.x + WikiHeader.BAND_LEAD,
		"the player reading started on the magnifier")
	var narrow := Vector2(411.0, 914.0)
	assert_eq(SearchBand.door_rect(narrow), Rect2(), "a narrow page claimed a magnifier lane")
	assert_almost_eq(WikiHeader.reading_left(narrow, back), back.end.x + WikiHeader.BAND_LEAD,
		0.01, "the reading left the back door")


func test_the_german_hubs_browse_on_desktop_and_phone() -> void:
	for phone in [false, true]:
		wiki.touch = phone
		wiki.ui_scale = 1.0 if not phone else 2.2
		for pair in [["BL", "BUNDESLIGA", 18], ["BL2", "2. BUNDESLIGA", 18]]:
			wiki.open(WikiModel.LEAGUE, str(pair[0]))
			await get_tree().process_frame
			assert_eq(str(wiki.page_data["title"]), str(pair[1]),
				"the German hub did not open (phone=%s)" % phone)
			assert_true(str(wiki.page_data["subtitle"]).contains("18 CLUBS"),
				"the German hub names the wrong club count (phone=%s)" % phone)
			assert_gte(wiki.body.rows().size(), int(pair[2]),
				"the German hub laid out no table (phone=%s)" % phone)
	wiki.touch = false
	wiki.ui_scale = 1.0
	wiki.open(WikiModel.LEAGUE, "")

func test_a_snapshot_date_reveals_its_weekday_on_hover() -> void:
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	var zone: Dictionary = {}
	for z in wiki.hints.zones:
		zone = z
	assert_false(zone.is_empty(), "the league page painted no snapshot date")
	wiki.mouse = (zone["rect"] as Rect2).get_center()
	assert_eq(str(wiki.tooltip.zone_at().get("date", "")), str(zone["date"]),
		"a hovered snapshot date did not reach the overlay")


func test_the_shared_bar_replaces_the_footer_copy() -> void:
	wiki.touch = false
	wiki.ui_scale = 1.0
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	assert_true(wiki.status_bar.shown(), "the encyclopedia bar did not show")
	var context: String = str(wiki.status_bar._context.text)
	assert_false(context.begins_with("SAVE"), "the encyclopedia bar went back to SAVE")
	assert_true(context.begins_with("SNAPSHOT · "), "the unbound bar lost SNAPSHOT: %s" % context)
	var texts: Array = []
	for node in wiki.chrome._labels.items:
		if (node as Label).visible:
			texts.append((node as Label).text)
	var joined := " ".join(PackedStringArray(texts))
	assert_false(joined.contains("CLICK A ROW"), "the old row hint survived")
	assert_false(joined.contains("ESC BACK"), "the old escape hint survived")
	assert_false(joined.contains("DRAG TO SCROLL"), "the old scroll hint survived")
	assert_false(joined.contains("SAVE"), "the old gold SAVE footer survived")
	assert_false(joined.contains("DATA  ·"), "the old DATA footer survived")
	assert_false(wiki.status_bar._tip.visible, "an unbound page painted a follow tip")


func test_table_rows_that_open_a_page_reserve_the_chevron_space() -> void:
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var built := WikiBody.layout(page["blocks"], 800.0, false, false)
	var head: Dictionary = {}
	for row in built["rows"]:
		if str(row["k"]) == "thead" and str((row["cols"] as Array)[0]) == "#":
			head = row
			break
	assert_true(bool(head.get("open_pad", false)), "the table did not reserve the chevron space")
	var widths := [0.4, 0.3, 0.3]
	var open_row := {"k": "trow", "rect": Rect2(0.0, 0.0, 800.0, 24.0),
		"cells": ["A", "B", "C"], "widths": widths, "text_cols": [0], "open_pad": true,
		"club_cell": 1, "target": {"page": WikiModel.TEAM, "id": "ENG-ARS1"}}
	var closed_row := {"k": "trow", "rect": Rect2(0.0, 0.0, 800.0, 24.0),
		"cells": ["A", "B", "C"], "widths": widths, "text_cols": [0], "open_pad": true,
		"target": {}}
	assert_almost_eq(WikiTableLayout.inner_width(open_row, open_row["rect"] as Rect2), 800.0 - 6.0 - 16.0, 0.01,
		"the chevron space is not 16 units")
	var expected := 6.0 + (800.0 - 22.0) * float(widths[0])
	assert_almost_eq(WikiTableLayout.cell_start(open_row, 1, open_row["rect"] as Rect2), expected,
		0.01, "the second cell does not follow the reserved space")
	var zones := WikiBodyLayout.name_zones(open_row, open_row["rect"] as Rect2)
	assert_eq(zones.size(), 1, "the club name zone went missing")
	var zone: Rect2 = zones[0]["rect"]
	assert_almost_eq(zone.position.x, expected, 0.01, "the name zone does not line up with its cell")
	assert_almost_eq(zone.size.x, WikiTableLayout.cell_width(open_row, 1, open_row["rect"] as Rect2),
		0.01, "the name zone does not share the cell width")
	var node := WikiRow.new()
	node.size = Vector2(800.0, 24.0)
	node.show_row(open_row, false)
	var open_seen := false
	for child in node.get_children():
		if child is Label and (child as Label).text == "›":
			open_seen = true
	assert_true(open_seen, "a row that opens a page shows no chevron")
	node.show_row(closed_row, false)
	for child in node.get_children():
		assert_false(child is Label and (child as Label).text == "›",
			"a row that opens nothing showed a chevron")
	node.free()


func test_page_strip_cues_show_only_while_more_chips_wait() -> void:
	var chips: Array = []
	for i in range(12):
		chips.append({"text": "PAGE %d" % i, "short": "P%d" % i,
			"target": {"page": WikiModel.TEAM, "id": "x"}})
	var built := WikiPageStrip.layout(wiki.f_bold, 200.0, chips)
	var strip := WikiPageStrip.new()
	strip.chips = chips
	strip.rects = built["rects"]
	strip.content_w = float(built["content"])
	strip.view_w = 200.0
	assert_true(strip.overflows(), "the strip fixture does not overflow")
	strip.scroll = 0.0
	assert_false(strip.cue_left(), "a left cue showed at the start")
	assert_true(strip.cue_right(), "a right cue did not show at the start")
	strip.scroll = strip.max_scroll()
	assert_true(strip.cue_left(), "a left cue did not show at the end")
	assert_false(strip.cue_right(), "a right cue showed at the end")
	strip.scroll = strip.max_scroll() * 0.5
	assert_true(strip.cue_left() and strip.cue_right(), "both cues did not show mid-strip")
	var wide := WikiPageStrip.layout(wiki.f_bold, 5000.0, chips)
	strip.rects = wide["rects"]
	strip.content_w = float(wide["content"])
	strip.view_w = 5000.0
	strip.scroll = 0.0
	assert_false(strip.cue_left() or strip.cue_right(), "cues showed when every chip fits")


func test_touch_table_rows_are_finger_sized() -> void:
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var desk := WikiBody.layout(page["blocks"], 1048.0, true, false)
	var touch := WikiBody.layout(page["blocks"], 1048.0, true, true)
	var desk_rows: Array = []
	var touch_rows: Array = []
	for row in desk["rows"]:
		if str(row["k"]) == "trow":
			desk_rows.append(row["rect"])
	for row in touch["rows"]:
		if str(row["k"]) == "trow":
			touch_rows.append(row)
	assert_eq(touch_rows.size(), desk_rows.size(), "the touch layout lost rows")
	assert_eq(touch_rows.size(), 36, "the league page lost clubs on a phone")
	assert_almost_eq((desk_rows[1] as Rect2).position.y - (desk_rows[0] as Rect2).position.y, 24.0, 0.01,
		"the desktop reading stopped being dense")


	var previous: Dictionary = {}
	for row in touch_rows:
		var r: Rect2 = row["rect"]
		assert_gte(r.size.y, 48.0, "a touch row is shorter than 48 units")
		if not previous.is_empty() and int(row["index"]) == int(previous["index"]) + 1:
			assert_almost_eq(r.position.y - (previous["rect"] as Rect2).position.y, WikiBody.TAP_ROW_H, 0.01,
				"two touch rows in one table do not share the finger pitch")
		previous = row


func test_a_touch_row_answers_a_press_after_scrolling() -> void:
	var body := WikiBody.new()
	body.size = Vector2(1096.0, 493.0)
	body.touch = true
	body.set_page(WikiModel.page(WikiModel.LEAGUE, ""), true)
	var checked := 0
	for row in body.rows():
		if str(row["k"]) != "trow" or (row["target"] as Dictionary).is_empty():
			continue
		var r: Rect2 = row["rect"]
		body.scroll_to(r.position.y - 120.0)
		var p := Vector2(40.0, r.position.y - body.scroll + r.size.y * 0.5)
		if p.y < 0.0 or p.y >= body.size.y:
			continue
		var hit: Dictionary = body.hit(p)
		assert_eq(str(hit.get("id", "")), str((row["target"] as Dictionary).get("id", "")),
			"a press in the middle of a row opened another club")
		checked += 1
	assert_gt(checked, 10, "no scrolled row answered a press")
	body.free()


func test_the_league_table_reserves_the_chevron_for_every_row() -> void:
	var built := WikiBody.layout(WikiModel.page(WikiModel.LEAGUE, "")["blocks"], 800.0, true,
		false)
	var seen := 0
	for row in built["rows"]:
		if str(row["k"]) == "thead" and str((row["cols"] as Array)[0]) == "#":
			seen += 1
			assert_true(bool(row.get("open_pad", false)),
				"the table heading did not reserve the chevron space")
		if str(row["k"]) == "trow" and str((row["cols"] as Array)[0]) == "#":
			seen += 1
			assert_true(bool(row.get("open_pad", false)),
				"a table row did not reserve the chevron space")
	assert_gte(seen, 21, "the league table lost its rows")

func test_the_club_page_opens_its_manager() -> void:
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	var chip: Dictionary = _chip_with_target("manager")
	assert_false(chip.is_empty(), "the club page has no door to its manager")
	var point: Vector2 = wiki.body.position + (chip["rect"] as Rect2).position + Vector2(20.0, 8.0)
	assert_true(wiki.tap(point), "the manager chip did not answer a tap")
	assert_eq(str(wiki.current()["page"]), "manager", "the manager chip opened another page")
	assert_eq(str(wiki.current()["id"]), "ENG-MUN1", "the manager chip opened another club's manager")
	assert_eq(str(wiki.page_data["title"]), "R. AMORIM", "the manager page did not render")
	assert_eq(wiki.crumb_pages().size(), 1, "the club should be one crumb back")
	wiki.key(KEY_ESCAPE)
	assert_eq(str(wiki.current()["page"]), "team", "escape did not walk back to the club")

func _first_data_row() -> Dictionary:
	for row in wiki.body.rows():
		if str(row["k"]) == "trow" and row.has("target"):
			return row
	return {}

func _row_with_target(page: String) -> Dictionary:
	for row in wiki.body.rows():
		var target: Dictionary = row.get("target", {})
		if str(row["k"]) == "trow" and str(target.get("page", "")) == page:
			return row
	return {}

func _chip_with_target(page: String) -> Dictionary:
	for row in wiki.body.rows():
		var target: Dictionary = row.get("target", {})
		if str(row["k"]) == "chip" and str(target.get("page", "")) == page:
			return row
	return {}


func test_a_phone_league_page_opens_on_the_table() -> void:
	for vp in [Vector2(914.0, 411.0), Vector2(640.0, 360.0)]:
		var box: Rect2 = WikiHeader.body_rect(vp, true, true, true)
		assert_lt(box.position.y, 120.0,
			"the phone header still spends the phone's screen on chrome at %s" % vp)
		var laid := WikiBody.layout(WikiModel.page(WikiModel.LEAGUE, "")["blocks"],
			box.size.x, true, true)
		var shown := 0
		for row in laid["rows"]:
			var r: Rect2 = row["rect"]
			if str(row["k"]) == "trow" and r.position.y >= 0.0 and r.end.y <= box.size.y:
				shown += 1
		assert_gte(shown, 3, "the phone league page opens on %d club rows at %s" % [shown, vp])
		assert_almost_eq(box.end.y,
			StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp), UiTheme.medium(),
				true), 0.01,
			"the phone wiki body stops above the bar at %s" % vp)


func _strip_size() -> int:
	return PLCompetitions.all().size() + PLRepositoryCatalogue.shared().cups().size()


func test_a_phone_league_page_keeps_its_competition_doors() -> void:
	var band: Rect2 = WikiHeader.strip_band(Vector2(914.0, 411.0), true)
	var chips := WikiPageStrip.items(WikiModel.page(WikiModel.LEAGUE, ""))
	var built := WikiPageStrip.layout(wiki.f_bold, band.size.x, chips, band.size.y)
	var rects: Array = built["rects"]
	assert_eq(rects.size(), _strip_size(), "the phone strip dropped a competition")
	var labels: Dictionary = {}
	for i in range(chips.size()):
		var r: Rect2 = rects[i]
		assert_gte(r.size.x, WikiPageStrip.MIN_W, "a strip cell is too narrow to name")
		assert_gte(r.size.y, UiChrome.TAP_H, "a strip cell is under a finger")
		var label := WikiPageStrip.label_for(wiki.f_bold, chips[i], r.size.x, bool(built["short"]))
		assert_false(label.ends_with("…"), "a strip cell cut a name to %s" % label)
		labels[label] = true
	assert_eq(labels.size(), _strip_size(), "two competitions share a strip name")
	var doors := WikiPageStrip.doors(band.position, rects, chips, 0.0, band.size.x)
	assert_gte(doors.size(), 1, "the phone strip lost a door to another competition")
	for door in doors:
		var r: Rect2 = door["rect"]
		assert_gte(r.size.y, UiChrome.TAP_H, "a strip door is too short to press")
		assert_gte(r.position.x, band.position.x - 0.5, "a strip door ran off the left")
		assert_lte(r.end.x, band.end.x + 0.5, "a strip door ran off the right")
	var seen: Array = []
	for row in WikiBody.layout(WikiModel.page(WikiModel.LEAGUE, "")["blocks"], band.size.x,
			true, true)["rows"]:
		if str(row["k"]) == "chip":
			seen.append(str(row["text"]))
	assert_eq(seen.size(), 20, "the phone body still repeats the competition strip's chips")


func test_the_phone_strip_scrolls_to_every_competition() -> void:
	var band: Rect2 = WikiHeader.strip_band(Vector2(914.0, 411.0), true)
	var page := WikiModel.page(WikiModel.LEAGUE, "")
	var chips := WikiPageStrip.items(page)
	var strip := WikiPageStrip.new()
	strip.rebuild(page, wiki.f_bold, band.size.x, band.size.y)
	assert_true(strip.overflows(), "the phone strip claims twenty names fit one band")
	strip.scroll = 0.0
	var reached: Dictionary = {}
	while true:
		for door in WikiPageStrip.doors(band.position, strip.rects, chips, strip.scroll,
				band.size.x):
			reached[str(door["id"])] = true
		if not strip.overflows():
			break
		var before := strip.scroll
		strip.scroll_by(band.size.x * 0.5)
		if is_equal_approx(before, strip.scroll):
			break
	assert_eq(reached.size(), _strip_size() - 1, "scrolling the strip missed a competition")
	assert_gte(strip.scroll, 0.0, "the strip scrolled before its start")
	assert_lte(strip.scroll, strip.max_scroll(), "the strip scrolled past its end")


func test_a_sideways_drag_scrolls_the_strip_not_the_page() -> void:
	wiki.touch = true
	wiki.ui_scale = 4.0
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	assert_true(wiki.strip.overflows(), "the phone strip should overflow")
	var at: Vector2 = WikiHeader.strip_band(wiki.design_vp(), wiki.touch).get_center()
	wiki.drag_from = at
	var seen: float = wiki.strip.scroll
	wiki.scroll_by(3.0, 90.0)
	assert_gt(wiki.strip.scroll, seen, "a sideways drag did not move the strip")
	wiki.drag_from = at
	var page_seen: float = wiki.body.scroll
	wiki.scroll_by(90.0, 2.0)
	assert_gt(wiki.body.scroll, page_seen, "a downward drag in the strip band skipped the page")
	wiki.touch = false
	wiki.ui_scale = 1.0


func test_a_competition_strip_door_opens_that_league() -> void:
	wiki.touch = true
	wiki.open(WikiModel.LEAGUE, "")
	var doors := WikiPageStrip.doors(Vector2.ZERO, wiki.strip.rects, wiki.strip.chips)
	assert_gte(doors.size(), 1, "the strip had no other competition to open")
	var door: Dictionary = doors[0]
	var want: String = str(door["id"]).substr(5)
	var cut := want.find(":")
	assert_gt(cut, 0, "a strip door lost its page id")
	wiki.click(str(door["id"]))
	assert_eq(str(wiki.current()["page"]), want.substr(0, cut),
		"the strip door opened another page kind")
	assert_eq(str(wiki.current()["id"]), want.substr(cut + 1),
		"the strip door opened another competition")


func test_a_phone_strip_names_the_league_it_cannot_fit() -> void:
	var chips := WikiPageStrip.items(WikiModel.page(WikiModel.LEAGUE, ""))
	var built := WikiPageStrip.layout(wiki.f_bold, 150.0, chips)
	assert_true(bool(built["short"]), "a strip narrower than its names kept the long ones")
	var rects: Array = built["rects"]
	assert_eq(rects.size(), _strip_size(), "the squeezed strip dropped a competition")
	assert_gt(float(built["content"]), 150.0, "the squeezed strip claims it fits")
	for r in rects:
		assert_lte((r as Rect2).size.x, 150.5, "a squeezed cell is wider than its band")


func test_the_desktop_header_keeps_its_title_and_dense_rows() -> void:
	var vp := Vector2(1600.0, 900.0)
	var box: Rect2 = WikiHeader.body_rect(vp, false, false, true)
	assert_almost_eq(box.position.y, 168.0, 0.01, "the desktop header moved")
	assert_almost_eq(box.size.y,
		StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp), UiTheme.medium(),
			true) - 168.0, 0.01, "the desktop body moved")
	var laid := WikiBody.layout(WikiModel.page(WikiModel.LEAGUE, "")["blocks"], box.size.x,
		false, false)
	var pitches: Array = []
	for row in laid["rows"]:
		if str(row["k"]) == "trow":
			pitches.append(row["rect"])
	assert_almost_eq((pitches[1] as Rect2).position.y - (pitches[0] as Rect2).position.y, 22.0,
		0.01, "the desktop table stopped being dense")


func test_the_peeled_sync_keeps_page_doors_and_interest() -> void:
	var lonely := LeagueSeason.new()
	wiki.bind_season(lonely)
	assert_eq(wiki.season, lonely, "binding a season did not stick")
	wiki.bind_season(lonely)
	assert_false(wiki.sync.has_method("set_currency"),
		"the peeled sync still exposes a currency setter")
	assert_false(WikiDoors.ROUTES.has("currency:"), "the currency door route is still registered")
	wiki.state.changed.emit("season")
	wiki.state.changed.emit("data")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	Prefs.save_attrs("SIMPLIFIED")
	wiki.open(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	await get_tree().process_frame
	assert_true(wiki.sync.set_attr_view("FULL"), "the attribute door did not flip")
	assert_eq(Prefs.load_attrs(), "FULL", "the attribute door did not save")
	wiki.click("attrs:SIMPLIFIED")
	assert_eq(Prefs.load_attrs(), "SIMPLIFIED", "the attribute click did not flip back")
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	assert_false(wiki.sync.set_attr_view("FULL"), "the league page accepted an attribute door")
	wiki.names.clear()
	wiki.body.names.clear()
	wiki.body.names.add(Rect2(0.0, 0.0, 80.0, 24.0), "ENG-MUN1")
	var at: Vector2 = wiki.body.position + Vector2(40.0, 12.0)
	assert_eq(str(wiki.interest.club_at.call(at)), "ENG-MUN1",
		"interest did not fall through to the body name")
	assert_eq(str(wiki.interest.club_at.call(Vector2(-50, -50))), "",
		"a miss still named a club")
	wiki.interest.on_changed.call()
	assert_true(wiki.body.followed is Dictionary, "followed redraw did not refresh the set")
	var hold: InterestHold = wiki.interest
	wiki.interest = _TickYes.new()
	wiki.sync.tick(0.01)
	wiki.interest = hold
	wiki.close()
	wiki.state.changed.emit("page")
	Prefs.save_attrs("SIMPLIFIED")
	Prefs.save_currency("GBP")
	wiki.season = null


class _TickYes extends InterestHold:
	func tick(_d: float) -> bool:
		return true


func test_clear_pending_asks_once_and_needs_a_confirm() -> void:
	var sheet := ConfirmSheet.new()
	add_child(sheet)
	var host := _ClearScreen.new()
	add_child(host)
	var flow := WikiFfpClear.new()
	flow.bind(sheet, host)
	flow.ask("", 2)
	assert_false(flow.is_open(), "an empty club opened the confirm")
	flow.ask("ENG-MUN1", 2)
	assert_true(flow.is_open(), "the clear flow did not open a confirm")
	assert_true(sheet.visible, "the confirm sheet is not showing")
	assert_eq(flow.hit(sheet.rect_for("confirm").get_center()), "ffp_clear_yes",
		"a confirm tap did not read yes")
	assert_eq(flow.hit(sheet.rect_for("cancel").get_center()), "ffp_clear_no",
		"a cancel tap did not read no")
	assert_eq(flow.hit(Vector2(-1, -1)), "", "a miss still named a clear door")
	flow.sync()
	host.vp = Vector2(1280.0, 720.0)
	flow.sync()
	flow.cancel(host)
	assert_false(flow.is_open(), "cancelling left the flow open")
	assert_false(sheet.visible, "cancelling left the sheet showing")
	assert_eq(host.refresh_count, 1, "cancel did not refresh the host")
	flow.ask("ENG-MUN1", 2)
	flow.answer(host)
	assert_false(flow.is_open(), "answering left the flow open")
	assert_eq(host.refresh_count, 2, "answer did not refresh the host")
	flow.clear()
	assert_eq(WikiFfpClear.new().hit(Vector2.ZERO), "", "an unbound flow named a door")
	sheet.queue_free()
	host.queue_free()


func test_a_clear_door_opens_the_confirm_without_a_save() -> void:
	var fake := _ClearScreen.new()
	add_child(fake)
	var sheet := ConfirmSheet.new()
	add_child(sheet)
	fake.ffp_clear = WikiFfpClear.new()
	fake.ffp_clear.bind(sheet, fake)
	fake.season = null
	var input := WikiScreenInput.new(fake)
	input.click("ffp_clear:")
	assert_false(fake.ffp_clear.is_open(), "an empty clear door opened the confirm")
	input.click("ffp_clear:ENG-MUN1")
	assert_true(fake.ffp_clear.is_open(), "the clear door did not open the confirm")
	assert_gte(fake.ffp_clear.season, 1, "the confirm asked for the wrong season")
	assert_eq(input.button_at(sheet.rect_for("confirm").get_center()), "ffp_clear_yes",
		"an open confirm did not own the press")
	input.scroll_by(40.0)
	assert_false(input.tap(Vector2(10, 10)), "an open confirm still answered a body tap")
	assert_true(input.key(KEY_ESCAPE), "escape did not own the confirm")
	assert_false(fake.ffp_clear.is_open(), "escape left the confirm open")
	input.click("ffp_clear:ENG-MUN1")
	assert_true(input.key(KEY_ENTER), "enter did not own the confirm")
	assert_false(fake.ffp_clear.is_open(), "enter left the confirm open")
	input.click("ffp_clear:ENG-MUN1")
	input.click("ffp_clear_no")
	assert_false(fake.ffp_clear.is_open(), "the no door left the confirm open")
	fake.ffp_clear.clear()
	sheet.queue_free()
	fake.queue_free()


func test_the_door_registry_ignores_empty_and_unknown_presses() -> void:
	var fake := _ClearScreen.new()
	add_child(fake)
	assert_false(WikiDoors.press(fake, ""), "an empty press was claimed")
	assert_false(WikiDoors.press(fake, "nothing"), "an unknown press was claimed")
	assert_false(WikiDoors.press(fake, "page:league"), "a page door without an id was claimed")
	assert_true(WikiDoors.press(fake, "page:league:PL"), "a page door was not claimed")
	assert_true(WikiDoors.today() is String, "the door registry lost its date reader")
	fake.queue_free()


func test_ffp_news_doors_and_headlines() -> void:
	assert_eq(LeagueMarketView.news_door({"war_id": "W1"}), "war:W1",
		"a war row did not keep its war door")
	assert_eq(LeagueMarketView.news_door({"deal_id": "D1"}), "deal:D1",
		"a deal row did not keep its deal door")
	assert_eq(LeagueMarketView.news_door({"club_id": "ENG-MUN1"}), "club:ENG-MUN1",
		"an FFP row did not open a club door")
	assert_eq(LeagueMarketView.news_door({}), "", "an empty row still named a door")
	assert_true(str(MarketNewsFeed.headline({
		"kind": MarketNews.FFP_EMBARGO, "club_name": "United"})).contains("EMBARGO"),
		"an embargo line lost its wording")
	assert_true(str(MarketNewsFeed.headline({
		"kind": MarketNews.FFP_LIFT, "club_name": "United"})).contains("CLEARS"),
		"a lift line lost its wording")
	assert_true(str(MarketNewsFeed.headline({
		"kind": MarketNews.FFP_BOOK, "club_name": "United", "points": 6})).contains("BOOKED"),
		"a book line lost its wording")
	assert_true(str(MarketNewsFeed.headline({
		"kind": MarketNews.FFP_CLEAR, "club_id": "ENG-MUN1", "points": 6})).contains("CLEARS"),
		"a clear line lost its wording")
	var news := LeagueNewsSheet.new()
	var items: Array = news.layout(Vector2(1280, 720), {"feed": [{
		"club_id": "ENG-MUN1", "kind": MarketNews.FFP_BOOK, "points": 6,
		"headline": "UNITED BOOKED"}]})
	assert_true(items.any(func(it): return str(it.get("id", "")).begins_with("club:")),
		"the news sheet did not paint a club door")
	var transfer := LeagueTransferSheet.new()
	var transfer_items: Array = transfer.layout(Vector2(1280, 720), {
		"windows": [], "any_open": true, "news": [{
			"club_id": "ENG-MUN1", "kind": MarketNews.FFP_BOOK, "points": 6,
			"headline": "UNITED BOOKED"}], "free_agents": [], "movers": []})
	assert_true(transfer_items.any(func(it): return str(it.get("id", "")).begins_with("club:")),
		"the transfer sheet did not paint a club door")


func test_the_screen_chrome_renders_buttons_and_lines_as_controls() -> void:
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	WikiHeader.paint(wiki)
	var view: WikiChromeView = wiki.chrome
	assert_gt(view._panels.size(), 0, "the chrome drew no door panels")
	var saw_back := false
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			saw_back = true
	assert_true(saw_back, "the chrome registered no back door")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	WikiHeader.paint(wiki)
	assert_gt(view._labels.size(), 0, "the club header drew no labels")


func test_the_wiki_scrollbar_thumb_tracks_the_padded_extent() -> void:
	var body := WikiBody.new()
	body.size = Vector2(913.0, 411.0)
	add_child(body)
	body.set_page(WikiModel.page(WikiModel.LEAGUE, ""), true)
	var raw := body._raw_height
	assert_gt(body.max_scroll(), 0.0, "the league page did not overflow")
	var screen := WikiScreen.new()
	screen.ui_scale = 100.0
	screen.touch = true
	add_child(screen)
	screen.body = body
	var view := WikiChromeView.new()
	add_child(view)
	var box := Rect2(24.0, 80.0, 800.0, 300.0)
	view.begin()
	WikiHeader._furniture(screen, view, Vector2(411.0, 914.0), box)
	view.end()
	var track := view._fills.items[0] as ColorRect
	var thumb := view._fills.items[1] as ColorRect
	var expected: float = track.size.y * clampf(body.size.y / body.content_height(), 0.06, 1.0)
	assert_almost_eq(thumb.size.y, expected, 0.01,
		"the wiki scrollbar thumb ignored the padded extent")
	var raw_only: float = track.size.y * clampf(body.size.y / raw, 0.06, 1.0)
	assert_lt(thumb.size.y, raw_only, "the wiki scrollbar thumb measured the raw height")
	body.scroll_to(body.max_scroll())
	view.begin()
	WikiHeader._furniture(screen, view, Vector2(411.0, 914.0), box)
	view.end()
	var end_thumb := view._fills.items[1] as ColorRect
	assert_almost_eq(end_thumb.position.y + end_thumb.size.y,
		track.position.y + track.size.y, 0.5,
		"the wiki scrollbar thumb did not end at the padded extent")
	screen.queue_free()
	view.queue_free()
	body.queue_free()


func test_the_player_page_refreshes_palette_on_a_data_change() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var original := str(PLDatabase.row(
		"SELECT club_id FROM player WHERE id = ?;", [player_id]).get("club_id", ""))
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.PLAYER, player_id)
	await get_tree().process_frame
	var before: Dictionary = wiki.page_data.get("palette", {})
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", ["ENG-CHE1", player_id])
	PLDatabase.invalidate_caches()
	wiki.state.changed.emit("data")
	await get_tree().process_frame
	var after: Dictionary = wiki.page_data.get("palette", {})
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [original, player_id])
	PLDatabase.invalidate_caches()
	wiki.close()
	assert_eq(before, WikiClubPalette.from_club(WikiModel.repo().club(original)),
		"the player page did not open on his club palette")
	assert_eq(after, WikiClubPalette.from_club(WikiModel.repo().club("ENG-CHE1")),
		"the data change did not refresh the player palette")
	assert_ne(after.get("bar"), before.get("bar"), "the refreshed player page kept the old accent")


class _ClearScreen:
	extends Control
	var ffp_clear: WikiFfpClear = null
	var season = null
	var interest := _NoInterest.new()
	var sync = null
	var state: Dictionary = {}
	var body = null
	var buttons: Array = []
	var names := InterestNames.new()
	var strip := WikiPageStrip.new()
	var ui_scale := 1.0
	var drag_from := Vector2(-10000, -10000)
	var touch := false
	var vp := Vector2(1200.0, 800.0)
	var refresh_count := 0

	func refresh() -> void:
		refresh_count += 1

	func design_vp() -> Vector2:
		return vp

	func back() -> void:
		pass

	func close() -> void:
		pass

	func push(_page: String, _id: String) -> void:
		pass


class _NoInterest:
	extends RefCounted
	func click(_id: String) -> bool:
		return false
	func is_open() -> bool:
		return false
	func close() -> void:
		pass


func test_the_follow_tip_wording_covers_clubs_players_and_touch() -> void:
	assert_eq(FollowTip.wording(false, false, false), ["", ""], "an empty page got a tip")
	assert_eq(FollowTip.wording(true, false, false),
		["HOLD A CLUB NAME TO FOLLOW IT", "HOLD A NAME TO FOLLOW"], "the club tip drifted")
	assert_eq(FollowTip.wording(false, true, false),
		["HOLD A PLAYER NAME TO FOLLOW THEM", "HOLD A NAME TO FOLLOW"], "the player tip drifted")
	assert_eq(FollowTip.wording(true, true, false),
		["HOLD A CLUB OR PLAYER NAME TO FOLLOW", "HOLD A NAME TO FOLLOW"],
		"the mixed tip drifted")
	assert_eq(FollowTip.wording(true, false, true),
		["LONG-PRESS A CLUB NAME TO FOLLOW IT", "LONG-PRESS A NAME TO FOLLOW"],
		"the touch club tip drifted")
	assert_eq(FollowTip.wording(false, true, true),
		["LONG-PRESS A PLAYER NAME TO FOLLOW THEM", "LONG-PRESS A NAME TO FOLLOW"],
		"the touch player tip drifted")
	assert_eq(FollowTip.wording(true, true, true),
		["LONG-PRESS A CLUB OR PLAYER NAME TO FOLLOW", "LONG-PRESS A NAME TO FOLLOW"],
		"the touch mixed tip drifted")
