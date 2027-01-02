extends GdToolsTest


const DEV_EXAMPLES_CLUB := "ENG-MUN1"
const DEV_EXAMPLES_SCROLLER_VP := 4.0
var wiki: Control = null
const PICKER_SEED := 2772
var _sort_backup := {}

func before_all() -> void:
	Prefs.path_override = TestScratch.file("wiki_screen_prefs.cfg")
	PLDatabase.cache_dir = TestScratch.dir("cache_test_screen")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	_sort_backup = Prefs.load_table_sorts()
	Prefs.save_table_sorts({})
	wiki = Control.new()
	wiki.set_script(load("res://scripts/ui/wiki_screen.gd"))
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wiki)
	await get_tree().process_frame
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")

func after_all() -> void:
	Prefs.save_table_sorts(_sort_backup)
	if is_instance_valid(wiki):
		wiki.queue_free()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	Prefs.path_override = ""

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
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("tab:SQUAD")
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
	var door: Rect2 = SearchBand.door_rect(Vector2(914.0, 411.0))
	assert_true(wiki.search.door_shown(), "the phone header kept the desktop search field")
	assert_false(band.intersects(door), "the competition strip overlaps the phone search door")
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
			assert_almost_eq(r.position.y - (previous["rect"] as Rect2).position.y, WikiBodyLayout.TAP_ROW_H, 0.01,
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


func test_the_screen_input_delegates_open_flows_to_their_owner() -> void:
	var input := FileAccess.get_file_as_string("res://scripts/ui/wiki_screen_input.gd")
	assert_false(input.is_empty(), "the wiki screen input did not load")
	for helper in ["func _flow_open(", "func _radar_picker(", "func _picker(",
			"func _jump(", "func _promote_open("]:
		assert_eq(input.find(helper), -1, "WikiScreenInput still owns %s" % helper)
	var flows := FileAccess.get_file_as_string("res://scripts/ui/wiki_screen_flows.gd")
	assert_false(flows.is_empty(), "the wiki screen flows did not load")
	for helper in ["static func button_at(", "static func scroll_by(",
			"static func key(", "static func overlay_open("]:
		assert_true(flows.contains(helper), "WikiScreenFlows lost %s" % helper)
	var doors := FileAccess.get_file_as_string("res://scripts/ui/wiki_doors.gd")
	assert_true(doors.contains("WikiScreenFlows.is_open("),
		"WikiDoors still probes open flows itself")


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
	WikiHeaderPaint.paint(wiki)
	var view: WikiChromeView = wiki.chrome
	assert_gt(view._panels.size(), 0, "the chrome drew no door panels")
	var saw_back := false
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			saw_back = true
	assert_true(saw_back, "the chrome registered no back door")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	WikiHeaderPaint.paint(wiki)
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
	WikiHeaderPaint.furniture(screen, view, Vector2(411.0, 914.0), box)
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
	WikiHeaderPaint.furniture(screen, view, Vector2(411.0, 914.0), box)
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


class _FitScreen:
	extends RefCounted
	var body = null


class _FitBody:
	extends RefCounted
	var size := Vector2.ZERO
	var scroll := 0.0
	var rows_data: Array = []

	func rows() -> Array:
		return rows_data

	func scroll_to(y: float) -> void:
		scroll = y


func _picker_team_page(club_id: String = "ENG-MUN1") -> void:
	WikiSquadColumns.reset()
	if wiki.picker != null and wiki.picker.is_open():
		wiki.picker.close()
	if wiki.jump != null and wiki.jump.is_open():
		wiki.jump.close()
	wiki.open("team", club_id)
	await get_tree().process_frame
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("tab:SQUAD")
	wiki.body.scroll_to(0.0)


func _picker_fresh(name: String):
	var season = MarketSandbox.open_cached(name, PICKER_SEED, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	return season


func _door_row(text: String) -> Dictionary:
	for raw in wiki.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) != "door":
			continue
		if str(row.get("text", "")).contains(text):
			return row
	return {}


func _squad_cols() -> Array:
	for raw in wiki.body.rows():
		var row: Dictionary = raw
		if not bool(row.get("abs", false)) or str(row.get("k", "")) != "thead":
			continue
		return row.get("cols", [])
	return []


func _squad_table_block(page: Dictionary) -> Dictionary:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if bool(block.get("squad_table", false)):
			return block
	return {}


func _preset_rect(built: Dictionary, name: String) -> Rect2:
	for raw in built["presets"]:
		var preset: Dictionary = raw
		if str(preset.get("name", "")) == name:
			return preset["rect"] as Rect2
	return Rect2()


func _option_item(built: Dictionary, id: String) -> Dictionary:
	for raw in built["items"]:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "option" and str(item.get("id", "")) == id:
			return item
	return {}


func test_the_columns_door_opens_a_modal_picker_that_consumes_its_presses() -> void:
	await _picker_team_page()
	var door := _door_row("COLUMNS")
	assert_false(door.is_empty(), "the club squad has no COLUMNS door")
	assert_true(str(door.get("text", "")).contains("DEFAULT"),
		"the COLUMNS door does not name the active preset")
	assert_true(_door_row("SIMPLIFIED").is_empty(), "the club squad kept a SIMPLIFIED door")
	var rect: Rect2 = door["rect"]
	var at: Vector2 = wiki.body.position + (rect.get_center() - Vector2(0.0, 0.0)) \
		- Vector2(0.0, wiki.body.scroll)
	assert_eq(wiki.body.button_id(at), "squadcols:open", "the COLUMNS door is not tappable")
	wiki.click("squadcols:open")
	assert_true(wiki.picker.is_open(), "the COLUMNS door did not open the picker")
	await get_tree().process_frame
	assert_gt(wiki.overlay.get_index(), wiki.body.get_index(),
		"the picker overlay sits under the scrolling body")
	assert_gt(wiki.overlay._labels.size(), 0, "the picker overlay drew no labels")
	WikiHeaderPaint.paint(wiki)
	var built: Dictionary = wiki.picker.layout(wiki.design_vp())
	var panel: Rect2 = built["panel"]
	var close_rect: Rect2 = built["close"]
	assert_eq(wiki.button_at(close_rect.get_center()), "squadpick:close",
		"CLOSE is not tappable")
	assert_eq(wiki.button_at(_preset_rect(built, "Face Stats").get_center()),
		"squadpick:preset:Face Stats", "the Face Stats preset is not tappable")
	var pos_item := _option_item(built, "pos")
	var pos_rect: Rect2 = pos_item["rect"]
	assert_eq(wiki.button_at(pos_rect.get_center()), "squadpick:col:pos",
		"a column row is not tappable")
	var player_item := _option_item(built, "player")
	assert_true(bool(player_item.get("pinned", false)), "PLAYER is not pinned in the picker")
	assert_eq(wiki.button_at((player_item["rect"] as Rect2).get_center()), "",
		"a pinned column still answered as a toggle")
	var outside := Vector2(panel.position.x - 12.0, panel.position.y + 20.0)
	assert_eq(wiki.button_at(outside), "squadpick:outside",
		"an outside press was not named as the close action")
	assert_eq(wiki.button_at(panel.position + Vector2(20.0, panel.size.y - 8.0)), "",
		"an empty panel press closed the picker")
	assert_false(wiki.tap(panel.get_center()), "a modal tap fell through to the body")
	wiki.click("squadpick:outside")
	assert_false(wiki.picker.is_open(), "an outside press did not close the picker")
	assert_true(wiki.is_open(), "an outside press closed the page under the picker")
	assert_eq(str(wiki.current().get("page", "")), "team", "an outside press walked back")
	wiki.click("squadcols:open")
	assert_true(wiki.key(KEY_ESCAPE), "Esc was not consumed by the picker")
	assert_false(wiki.picker.is_open(), "Esc did not close the picker")
	assert_eq(str(wiki.current().get("page", "")), "team", "Esc walked back behind the picker")
	wiki.click("squadcols:open")
	assert_true(wiki.key(KEY_BACKSPACE), "Backspace was not consumed by the picker")
	assert_false(wiki.picker.is_open(), "Backspace did not close the picker")
	wiki.click("squadcols:open")
	var page_scroll: float = wiki.body.scroll
	assert_true(wiki.key(KEY_DOWN), "a modal key fell through")
	assert_eq(wiki.body.scroll, page_scroll, "a picker key scrolled the page behind it")
	wiki.click("squadpick:close")
	assert_false(wiki.picker.is_open(), "CLOSE did not close the picker")
	WikiSquadColumns.reset()


func test_presets_and_column_edits_apply_save_and_relabel_the_door() -> void:
	await _picker_team_page()
	wiki.click("squadcols:open")
	wiki.click("squadpick:preset:Face Stats")
	await get_tree().process_frame
	var saved := WikiSquadColumns.load()
	assert_eq(saved["columns"], WikiSquadColumns.preset_columns("Face Stats"),
		"choosing Face Stats did not save its column set")
	assert_true(str(_door_row("COLUMNS").get("text", "")).contains("FACE STATS"),
		"the COLUMNS door did not name Face Stats")
	var cols := _squad_cols()
	assert_in("PAC", cols, "Face Stats did not add the outfield face columns")
	assert_in("DIV", cols, "Face Stats did not add the keeper face columns")
	assert_false(cols.has("REG"), "Face Stats kept the registration columns")
	wiki.click("squadpick:col:pos")
	await get_tree().process_frame
	saved = WikiSquadColumns.load()
	assert_false((saved["columns"] as Array).has("pos"), "unchecking POS did not save")
	assert_eq(WikiSquadColumns.preset_of(saved), "CUSTOM", "an edited set stayed Face Stats")
	assert_true(str(_door_row("COLUMNS").get("text", "")).contains("CUSTOM"),
		"the COLUMNS door did not read CUSTOM after an edit")
	wiki.click("squadpick:col:note")
	saved = WikiSquadColumns.load()
	assert_true((saved["columns"] as Array).has("note"), "enabling NOTE did not save it")
	assert_true((saved["forced"] as Array).has("note"), "enabling NOTE did not force it on")
	wiki.click("squadpick:preset:Default")
	saved = WikiSquadColumns.load()
	assert_eq(saved["columns"], WikiSquadColumns.DEFAULT_IDS,
		"choosing Default did not restore its column set")
	assert_true((saved["forced"] as Array).is_empty(), "choosing Default kept a forced column")
	assert_eq(WikiSquadColumns.preset_of(saved), "DEFAULT", "Default did not read back")
	wiki.picker.close()
	wiki.open("player", TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	await get_tree().process_frame
	var ids: Array = []
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "door":
			ids.append(str((row as Dictionary).get("id", "")))
	assert_true(ids.has("attrs:SIMPLIFIED") and ids.has("attrs:FULL"),
		"the player page lost its SIMPLIFIED/FULL door")
	assert_false(ids.has("squadcols:open"), "the player page grew a squad column door")
	await _picker_team_page()


func test_the_picker_scrolls_its_list_instead_of_the_page() -> void:
	await _picker_team_page()
	wiki.touch = true
	wiki.click("squadcols:open")
	WikiHeaderPaint.paint(wiki)
	var built: Dictionary = wiki.picker.layout(wiki.design_vp())
	assert_gt(float(built["max_scroll"]), 0.0, "the phone picker list does not overflow")
	var page_scroll: float = wiki.body.scroll
	wiki.scroll_by(140.0)
	assert_gt(wiki.picker.scroll, 0.0, "the picker list did not scroll")
	assert_eq(wiki.body.scroll, page_scroll, "the picker scroll moved the page behind it")
	wiki.picker.scroll_by(100000.0)
	assert_almost_eq(wiki.picker.scroll, float(built["max_scroll"]), 0.01,
		"the picker list did not clamp at its end")
	wiki.picker.close()
	WikiSquadColumns.reset()
	wiki.touch = false


func test_the_picker_layout_clears_the_bottom_band_and_search_on_both_screens() -> void:
	await _picker_team_page()
	wiki.touch = true
	wiki.picker.open(wiki, WikiSquadColumns.default_state())
	var phone_vp := Vector2(913.0, 411.0)
	var phone: Dictionary = wiki.picker.layout(phone_vp)
	var phone_panel: Rect2 = phone["panel"]
	assert_lte(phone_panel.end.y, phone_vp.y - 56.0,
		"the phone picker entered the reserved bottom band")
	assert_false(phone_panel.intersects(SearchBand.door_rect(phone_vp)),
		"the phone picker intersects the global search door")
	assert_almost_eq((_preset_rect(phone, "Default").size.y), 44.0, 0.01,
		"a phone preset row is not a 44-unit touch row")
	assert_almost_eq(float((_option_item(phone, "num")["full"] as Rect2).size.y), 44.0, 0.01,
		"a phone option row is not a 44-unit touch row")
	wiki.search.state.expanded = true
	phone = wiki.picker.layout(phone_vp)
	phone_panel = phone["panel"]
	assert_false(phone_panel.intersects(SearchBand.field_over_band(phone_vp)),
		"the phone picker intersects an expanded global search field")
	wiki.search.state.expanded = false
	wiki.touch = false
	wiki.picker.open(wiki, WikiSquadColumns.default_state())
	var desk_vp := Vector2(1600.0, 900.0)
	var desk: Dictionary = wiki.picker.layout(desk_vp)
	var desk_panel: Rect2 = desk["panel"]
	assert_gte(desk_panel.position.y, 168.0, "the desktop picker entered the header and search")
	assert_lte(desk_panel.end.y, desk_vp.y - 56.0,
		"the desktop picker entered the reserved bottom band")
	assert_almost_eq(float((_option_item(desk, "num")["full"] as Rect2).size.y), 32.0, 0.01,
		"a desktop option row is not a compact row")
	var groups := {}
	for raw in desk["items"]:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "title":
			groups[str(item.get("text", ""))] = true
	for title in ["CORE INFO", "REGISTRATION & AVAILABILITY", "FACE ATTRIBUTES",
			"DETAILED ATTRIBUTES", "EXTRAS", "SEASON STATS", "CONTRACT"]:
		assert_true(groups.has(title), "the picker lost the %s category" % title)
	wiki.picker.close()
	WikiSquadColumns.reset()
	wiki.touch = false


func test_toggling_a_column_keeps_the_scroll_and_runs_only_the_new_batch() -> void:
	var season = _picker_fresh("Picker Toggle")
	assert_not_null(wiki, "the wiki screen is missing")
	wiki.ui_scale = 2.0
	WikiSquadColumns.reset()
	wiki.open("team", _club())
	await get_tree().process_frame
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("tab:SQUAD")
	assert_gt(wiki.body.max_scroll(), 0.0, "the save club page did not scroll")
	wiki.body.scroll_to(60.0)
	var before_scroll: float = wiki.body.scroll
	wiki.click("squadcols:open")
	PLDatabase.query_count = 0
	wiki.click("squadpick:col:pos")
	assert_eq(PLDatabase.query_count, 0, "toggling POS ran an SQL query")
	assert_almost_eq(wiki.body.scroll, before_scroll, 0.01,
		"toggling a column lost the vertical scroll position")
	PLDatabase.query_count = 0
	wiki.picker.press_column(wiki, "apps")
	assert_eq(PLDatabase.query_count, 1, "adding APPS did not run exactly one batched read")
	assert_almost_eq(wiki.body.scroll, before_scroll, 0.01,
		"adding a season column lost the vertical scroll position")
	var table := _squad_table_block(wiki.page_data)
	assert_in("APPS", table.get("cols", []), "the refreshed squad table lost APPS")
	assert_eq(str(wiki.current().get("page", "")), "team", "the picker closed the page")
	wiki.picker.close()
	wiki.jump.close()
	season.close()
	WikiSquadColumns.reset()
	wiki.touch = false
	wiki.ui_scale = 1.0


func test_the_picker_hints_follow_the_bound_season_and_auto_hidden_columns() -> void:
	var season = _picker_fresh("Picker Hints")
	assert_not_null(wiki, "the wiki screen is missing")
	WikiSquadColumns.reset()
	wiki.open("team", _club())
	await get_tree().process_frame
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("tab:SQUAD")
	wiki.click("squadcols:open")
	WikiHeaderPaint.paint(wiki)
	var built: Dictionary = wiki.picker.layout(wiki.design_vp())
	assert_eq(str(_option_item(built, "cond").get("hint", "")), "",
		"COND showed SEASON ONLY while a season was bound")
	assert_eq(str(_option_item(built, "note").get("hint", "")), "SHOWN WHEN PRESENT",
		"the auto-hidden NOTE column lost its hint")
	assert_eq(str(_option_item(built, "status").get("hint", "")), "SHOWN WHEN PRESENT",
		"the auto-hidden STATUS column lost its hint")
	wiki.click("squadpick:preset:Face Stats")
	wiki.click("squadpick:col:note")
	built = wiki.picker.layout(wiki.design_vp())
	var note_item := _option_item(built, "note")
	assert_true(bool(note_item.get("on", false)), "enabling NOTE did not tick it")
	assert_eq(str(note_item.get("hint", "")), "",
		"a forced NOTE column kept the auto-hide hint")
	wiki.picker.close()
	wiki.jump.close()
	season.close()
	WikiSquadColumns.reset()
	wiki.touch = false
	wiki.ui_scale = 1.0


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))


func test_desktop_tabs_filter_blocks_reset_scroll_and_remember_the_tab() -> void:
	wiki.ui_scale = 2.0
	wiki.touch = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	WikiHeaderPaint.paint(wiki)
	assert_eq(str(wiki.current().get("tab", "")), "OVERVIEW",
		"a club page did not open on OVERVIEW")
	var tab_ids: Array = []
	for b in wiki.buttons:
		if str(b["id"]).begins_with("tab:"):
			tab_ids.append(str(b["id"]))
	assert_in("tab:OVERVIEW", tab_ids, "the club DESKTOP tab bar lost OVERVIEW")
	assert_in("tab:SQUAD", tab_ids, "the club DESKTOP tab bar lost SQUAD")
	assert_true(_row_with_target("player").is_empty(),
		"OVERVIEW still shows squad rows before the SQUAD tab opens")
	PLDatabase.query_count = 0
	wiki.click("tab:SQUAD")
	assert_eq(PLDatabase.query_count, 0, "switching a tab ran an SQL query")
	assert_eq(str(wiki.current().get("tab", "")), "SQUAD", "the SQUAD tab was not remembered")
	assert_false(_row_with_target("player").is_empty(), "the SQUAD tab drew no player rows")
	wiki.body.scroll_to(60.0)
	wiki.click("tab:OVERVIEW")
	assert_eq(wiki.body.scroll, 0.0, "switching back to OVERVIEW kept the old scroll")
	wiki.click("tab:SQUAD")
	wiki.push(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	await get_tree().process_frame
	assert_eq(str(wiki.current().get("page", "")), "player", "the player page did not push")
	wiki.back()
	await get_tree().process_frame
	assert_eq(str(wiki.current().get("page", "")), "team", "back did not return to the club")
	assert_eq(str(wiki.current().get("tab", "")), "SQUAD", "back forgot the active tab")
	assert_false(_row_with_target("player").is_empty(), "the returned SQUAD tab drew no rows")
	wiki.ui_scale = 1.0


func test_desktop_tabs_are_keyboard_focusable_and_activatable() -> void:
	wiki.ui_scale = 2.0
	wiki.touch = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(wiki.key(KEY_TAB), "Tab did not focus the tab bar")
	assert_eq(wiki.tab_focus, 0, "Tab did not focus the first tab")
	assert_true(wiki.key(KEY_RIGHT), "Right did not move the tab focus")
	assert_eq(wiki.tab_focus, 1, "Right did not focus the second tab")
	assert_true(wiki.key(KEY_ENTER), "Enter did not activate the focused tab")
	assert_eq(str(wiki.current().get("tab", "")), "SQUAD", "Enter activated the wrong tab")
	assert_true(wiki.key(KEY_ESCAPE), "Esc did not clear the tab focus")
	assert_eq(wiki.tab_focus, -1, "Esc left the tab focus on")
	assert_eq(str(wiki.current().get("page", "")), "team", "Esc walked back off the page")
	var count: int = WikiTabs.tabs_for(wiki.page_data).size()
	assert_true(SheetPointer.key_press(wiki, KEY_TAB, true), "Shift+Tab was not taken")
	assert_eq(wiki.tab_focus, count - 1, "Shift+Tab did not focus the last tab")
	assert_true(wiki.key(KEY_TAB, true), "Shift+Tab did not step backward")
	assert_eq(wiki.tab_focus, count - 2, "Shift+Tab moved focus forward")
	assert_true(wiki.key(KEY_TAB), "Tab did not step forward")
	assert_eq(wiki.tab_focus, count - 1, "Tab moved focus backward")
	assert_true(wiki.key(KEY_ESCAPE), "Esc did not clear the tab focus")
	assert_eq(wiki.tab_focus, -1, "Esc left the tab focus on")
	assert_true(wiki.key(KEY_TAB), "Tab did not return to the tab bar")
	assert_eq(wiki.tab_focus, 0, "Tab did not focus the first tab again")
	assert_true(wiki.key(KEY_SPACE), "Space did not activate the focused tab")
	assert_eq(str(wiki.current().get("tab", "")), "OVERVIEW", "Space activated another tab")
	wiki.ui_scale = 1.0


func test_phone_sections_band_opens_a_scrollable_list_and_scrolls_to_the_heading() -> void:
	wiki.ui_scale = 4.0
	wiki.touch = true
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	WikiHeaderPaint.paint(wiki)
	var vp: Vector2 = wiki.design_vp()
	assert_false(WikiTabs.desktop(vp), "the phone did not stay on continuous scroll")
	var band: Rect2 = WikiNavBand.band_rect_at(wiki, vp)
	assert_gt(band.size.y, 43.0, "the phone sections band is not 44 units tall")
	assert_almost_eq(wiki.body.position.y, band.end.y, 0.5,
		"the phone body did not start under the sections band")
	assert_lte(band.end.y, vp.y - 56.0,
		"the sections band entered the reserved bottom band")
	var found_band := false
	for b in wiki.buttons:
		if str(b["id"]) == "jump:open":
			found_band = true
	assert_true(found_band, "the phone page registered no sections band door")
	var rows := WikiJump.sections(wiki)
	assert_gte(rows.size(), 2, "the phone page listed fewer than two sections")
	wiki.click("jump:open")
	assert_true(wiki.jump.is_open(), "the sections band did not open its list")
	await get_tree().process_frame
	var list_built: Dictionary = wiki.jump.layout(vp)
	assert_lte((list_built["panel"] as Rect2).end.y,
		vp.y - 56.0,
		"the section list entered the reserved bottom band")
	assert_almost_eq(float((list_built["items"][0] as Dictionary).get("full", Rect2()).size.y),
		44.0, 0.01, "a phone section row is not a 44-unit touch row")
	var page_scroll: float = wiki.body.scroll
	if float(list_built["max_scroll"]) > 0.01:
		wiki.scroll_by(120.0)
		assert_gt(wiki.jump.scroll, 0.0, "the section list did not scroll")
		assert_eq(wiki.body.scroll, page_scroll, "the section list scroll moved the page")
	var target := -1
	for i in range(rows.size()):
		if str(rows[i]["text"]) == "SQUAD":
			target = i
	assert_gt(target, 0, "the phone club page has no SQUAD heading")
	var item_rect: Rect2 = (wiki.jump.layout(vp)["items"][target] as Dictionary)["rect"]
	assert_gt(item_rect.size.y, 0.0, "the SQUAD heading is not visible in the open list")
	wiki.click("jump:%d" % target)
	assert_false(wiki.jump.is_open(), "tapping a heading did not close the section list")
	assert_almost_eq(wiki.body.scroll, float(rows[target]["y"]), 0.5,
		"the heading was not scrolled to the top of the body")
	assert_eq(WikiJump.top_heading(wiki), "SQUAD", "the current section did not follow the jump")
	wiki.click("jump:open")
	var before: float = wiki.body.scroll
	assert_true(wiki.key(KEY_ESCAPE), "Esc was not consumed by the section list")
	assert_false(wiki.jump.is_open(), "Esc did not close the section list")
	assert_true(wiki.is_open() and wiki.body.scroll == before,
		"Esc walked back behind the section list")
	wiki.click("jump:open")
	assert_true(wiki.key(KEY_BACKSPACE), "Backspace was not consumed by the section list")
	assert_false(wiki.jump.is_open(), "Backspace did not close the section list")
	wiki.click("jump:open")
	var panel: Rect2 = wiki.jump.layout(vp)["panel"]
	assert_eq(wiki.button_at(Vector2(panel.position.x - 4.0, panel.position.y + 20.0)),
		"jump:outside", "an outside press was not named as the close action")
	wiki.click("jump:outside")
	assert_false(wiki.jump.is_open(), "an outside press did not close the section list")
	assert_true(wiki.is_open(), "an outside press closed the page")
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	WikiHeaderPaint.paint(wiki)
	var strip: Rect2 = WikiHeader.strip_band(vp, true)
	var league_band: Rect2 = WikiNavBand.band_rect_at(wiki, vp)
	assert_gte(league_band.position.y, strip.end.y,
		"the phone jump band overlapped the competition strip")
	assert_gte(wiki.body.position.y, league_band.end.y,
		"the league body overlapped the jump band")
	wiki.touch = false
	wiki.ui_scale = 1.0


func test_resizing_across_the_breakpoint_rebuilds_and_keeps_the_visible_section_tab() -> void:
	wiki.ui_scale = 2.0
	wiki.touch = true
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(WikiTabs.desktop(wiki.design_vp()), "the 800-wide layout is not desktop")
	var rows := WikiJump.sections(wiki)
	wiki.ui_scale = 4.0
	for i in range(2):
		await get_tree().process_frame
	assert_false(WikiTabs.desktop(wiki.design_vp()), "the phone layout kept desktop tabs")
	rows = WikiJump.sections(wiki)
	var target := -1
	for i in range(rows.size()):
		if str(rows[i]["text"]) == "SQUAD":
			target = i
	assert_gte(target, 0, "the rebuilt phone page has no SQUAD section")
	wiki.body.scroll_to(float(rows[target]["y"]))
	assert_eq(WikiJump.top_heading(wiki), "SQUAD", "the phone scroll missed SQUAD")
	wiki.ui_scale = 2.0
	for i in range(2):
		await get_tree().process_frame
	assert_true(WikiTabs.desktop(wiki.design_vp()), "the desktop layout did not rebuild")
	assert_eq(str(wiki.current().get("tab", "")), "SQUAD",
		"the desktop tab did not default to the first visible section")
	assert_false(_row_with_target("player").is_empty(),
		"the rebuilt desktop SQUAD tab showed no rows")
	wiki.ui_scale = 4.0
	for i in range(2):
		await get_tree().process_frame
	assert_false(WikiTabs.desktop(wiki.design_vp()), "the phone layout did not rebuild from desktop")
	rows = WikiJump.sections(wiki)
	var squad_y := -1.0
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("text", "")) == "SQUAD":
			squad_y = float(row["y"])
	assert_gte(squad_y, 0.0, "the rebuilt phone page has no SQUAD section")
	assert_almost_eq(wiki.body.scroll, squad_y, 0.5,
		"resizing into phone mode did not scroll to the first visible section")
	assert_eq(WikiJump.top_heading(wiki), "SQUAD",
		"resizing into phone mode lost the visible section")
	wiki.touch = false
	wiki.ui_scale = 1.0


func test_the_page_column_fills_the_usable_width_without_the_cap() -> void:
	for vp in [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
			Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]:
		var col: Rect2 = WikiHeader.page_column(vp)
		assert_almost_eq(col.position.x, 24.0, 0.01,
			"the page column left the margin at %s" % vp)
		assert_almost_eq(col.size.x, vp.x - 48.0, 0.01,
			"the page column kept the 1160 cap at %s" % vp)
		var m: Dictionary = WikiHeader.metrics(vp, false, false, true)
		assert_almost_eq(float(m["width"]), vp.x - 48.0, 0.01,
			"the header metrics kept the 1160 cap at %s" % vp)
		var body: Rect2 = WikiHeader.body_rect(vp, false, false, true)
		assert_almost_eq(body.position.x, 24.0, 0.01,
			"the body left the margin at %s" % vp)
		assert_almost_eq(body.size.x, vp.x - 48.0, 0.01,
			"the body lost its usable width at %s" % vp)
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	WikiHeaderPaint.paint(wiki)
	var vp: Vector2 = wiki.design_vp()
	assert_almost_eq(vp.x, 1600.0, 0.5, "the desktop test viewport moved")
	var tabs: Array = []
	for b in wiki.buttons:
		if str(b["id"]).begins_with("tab:"):
			tabs.append(b["rect"] as Rect2)
	assert_gt(tabs.size(), 1, "the desktop team page drew no tab bar")
	var left := 1e9
	var right := 0.0
	for rect in tabs:
		left = minf(left, (rect as Rect2).position.x)
		right = maxf(right, (rect as Rect2).end.x)
	assert_almost_eq(left, 24.0, 0.5, "the tab bar did not start at the 24-unit margin")
	assert_lte(right, vp.x - 24.0 + 0.5, "the tab bar ran past the right margin")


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


func _clean_pref_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_prefs_table_sorts_round_trip_and_section_storage() -> void:
	var path := TestScratch.file("wiki_table_sort_prefs.cfg")
	_clean_pref_file(path)
	assert_eq(Prefs.load_table_sorts(path), {}, "a missing file did not load an empty map")
	var sorts := {
		"team.squad": {"col": "ovr", "dir": "desc"},
		"league.table": {"col": "club", "dir": "asc"},
	}
	assert_true(Prefs.save_table_sorts(sorts, path), "the sort map was not saved")
	assert_eq(Prefs.load_table_sorts(path), sorts, "the sort map did not round-trip")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(path), OK, "the prefs file did not load as a config")
	var raw: Variant = cfg.get_value(Prefs.SECTION_UI, Prefs.KEY_TABLE_SORTS, "")
	assert_eq(typeof(raw), TYPE_STRING, "the sort map was not stored as a JSON string")
	var parsed: Variant = JSON.parse_string(str(raw))
	assert_eq(parsed, sorts, "the stored JSON did not match the sort map")
	_clean_pref_file(path)


func test_prefs_table_sorts_ignore_malformed_entries_and_keep_valid_ones() -> void:
	var path := TestScratch.file("wiki_table_sort_bad_prefs.cfg")
	_clean_pref_file(path)
	var cfg := ConfigFile.new()
	cfg.set_value(Prefs.SECTION_UI, Prefs.KEY_TABLE_SORTS, "{not json")
	assert_eq(cfg.save(path), OK, "the malformed fixture was not written")
	assert_eq(Prefs.load_table_sorts(path), {}, "malformed JSON was not ignored")
	cfg.set_value(Prefs.SECTION_UI, Prefs.KEY_TABLE_SORTS, "[1, 2]")
	assert_eq(cfg.save(path), OK, "the non-dictionary fixture was not written")
	assert_eq(Prefs.load_table_sorts(path), {}, "a non-dictionary root was not ignored")
	cfg.set_value(Prefs.SECTION_UI, Prefs.KEY_TABLE_SORTS, JSON.stringify({
		"team.squad": {"col": "ovr", "dir": "desc"},
		"bad.col": {"col": "", "dir": "desc"},
		"bad.dir": {"col": "ovr", "dir": "sideways"},
		"bad.type": {"col": 5, "dir": "asc"},
		"bad.entry": "nope",
		"": {"col": "ovr", "dir": "asc"},
	}))
	assert_eq(cfg.save(path), OK, "the mixed fixture was not written")
	assert_eq(Prefs.load_table_sorts(path), {"team.squad": {"col": "ovr", "dir": "desc"}},
		"malformed entries were not filtered out")
	var loaded := Prefs.load_table_sorts(path)
	loaded["cup.bracket"] = {"col": "score", "dir": "desc"}
	assert_true(Prefs.save_table_sorts(loaded, path), "the mixed map was not saved")
	assert_eq(Prefs.load_table_sorts(path), {
		"team.squad": {"col": "ovr", "dir": "desc"},
		"cup.bracket": {"col": "score", "dir": "desc"},
	}, "writing a new table dropped a valid entry")
	_clean_pref_file(path)


func test_a_hidden_saved_column_keeps_the_preference() -> void:
	var path := TestScratch.file("wiki_table_sort_hidden_prefs.cfg")
	_clean_pref_file(path)
	var sorts := {"team.squad": {"col": "ovr", "dir": "desc"}}
	assert_true(Prefs.save_table_sorts(sorts, path), "the fixture pref was not saved")
	var rows: Array = [
		{"cells": ["b"], "sort_keys": [2]},
		{"cells": ["a"], "sort_keys": [10]},
	]
	var block := {
		"k": "table", "table_id": "team.squad", "cols": ["num"], "col_ids": ["num"],
		"sortable": [true], "rows": rows,
	}
	WikiTableSort.apply_blocks([block], Prefs.load_table_sorts(path))
	var ids: Array = []
	for raw in block["rows"]:
		ids.append(str(((raw as Dictionary)["cells"] as Array)[0]))
	assert_eq(ids, ["b", "a"], "a hidden saved column reordered the table")
	assert_eq(str(block.get("sort_col", "x")), "", "a hidden saved column drew an active header")
	assert_eq(Prefs.load_table_sorts(path), sorts,
		"a hidden saved column erased the stored preference")
	_clean_pref_file(path)


func _season(name: String):
	var season = MarketSandbox.open_cached(name, PICKER_SEED, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	return season


func _open_squad(club_id: String = "ENG-MUN1") -> void:
	WikiSquadColumns.reset()
	wiki.open("team", club_id)
	await get_tree().process_frame
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("tab:SQUAD")
	wiki.body.scroll_to(0.0)
	await get_tree().process_frame


func _table_row(rows: Array, table_id: String) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "thead":
			continue
		if str(row.get("table_id", "")) == table_id:
			return row
	return {}


func _squad_head() -> Dictionary:
	return _table_row(wiki.body.rows(), "team.squad")


func _squad_sort_block() -> Dictionary:
	return _squad_table_block(wiki.page_data)


func _ids_of(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		var target: Dictionary = (raw as Dictionary).get("target", {})
		out.append(str(target.get("id", "")))
	return out


func _col_point(head: Dictionary, col_id: String) -> Vector2:
	var ids: Array = head.get("col_ids", [])
	var idx := ids.find(col_id)
	assert_gte(idx, 0, "the table has no %s column" % col_id)
	var widths: Array = head.get("widths", [])
	var x := 0.0
	for i in range(idx):
		x += float(widths[i])
	var cw := float(widths[idx])
	if bool(head.get("abs", false)):
		if idx >= int(head.get("pinned", 0)):
			x -= float(head.get("scroll_x", 0.0))
	else:
		var base_w: float = maxf(float((head["rect"] as Rect2).size.x)
			- WikiTableLayout.open_space(head), 0.0)
		x *= base_w
		cw *= base_w
	var rect: Rect2 = wiki.body.head_rect(head)
	return wiki.body.position + Vector2(x + cw * 0.5, rect.position.y + rect.size.y * 0.5)


func _keys_of(table: Dictionary, col_id: String) -> Array:
	var idx := (table.get("col_ids", []) as Array).find(col_id)
	var out: Array = []
	for raw in table.get("rows", []):
		out.append(WikiTableSort.row_key(raw, idx))
	return out


func _assert_monotonic(keys: Array, dir: String, label: String) -> void:
	var seen_empty := false
	var previous: Variant = null
	var sign := 1 if dir == "asc" else -1
	for key in keys:
		if WikiTableSort.is_empty(key):
			seen_empty = true
			continue
		assert_false(seen_empty, "%s put an empty above a real value" % label)
		if previous != null:
			var cmp := WikiTableSort.compare_keys(previous, key)
			assert_true(cmp * sign <= 0, "%s is out of order for %s" % [label, dir])
		previous = key


func _check_column(table: Dictionary, col_id: String, dir: String) -> void:
	WikiTableSort.apply_blocks([table], {"team.squad": {"col": col_id, "dir": dir}})
	assert_eq(str(table.get("sort_col", "")), col_id, "%s was not recorded as sorted" % col_id)
	assert_eq(str(table.get("sort_dir", "")), dir, "%s recorded the wrong direction" % col_id)
	_assert_monotonic(_keys_of(table, col_id), dir, col_id)


func _synthetic_block(sortable: Array = [true, true, false]) -> Dictionary:
	var rows: Array = []
	for i in range(6):
		rows.append({
			"cells": [str(10 - i), "Row %d" % i, "ACT"],
			"target": {"page": "team", "id": "ENG-ARS1"},
			"sort_keys": [10 - i, "Row %d" % i, "ACT"],
		})
	return {
		"k": "table", "table_id": "test.table", "fixed": true, "pinned": 1,
		"cols": ["A", "B", "ACTION"], "col_ids": ["a", "b", "action"],
		"sortable": sortable, "min_widths": [80.0, 180.0, 120.0],
		"text_cols": [0, 1], "sort_col": "a", "sort_dir": "desc", "rows": rows,
	}


func _descending(keys: Array) -> bool:
	var previous: Variant = null
	for key in keys:
		if WikiTableSort.is_empty(key):
			return false
		if previous != null and WikiTableSort.compare_keys(previous, key) < 0:
			return false
		previous = key
	return true


func _ascending(keys: Array) -> bool:
	var previous: Variant = null
	for key in keys:
		if WikiTableSort.is_empty(key):
			return false
		if previous != null and WikiTableSort.compare_keys(previous, key) > 0:
			return false
		previous = key
	return true


func test_sort_header_heights_are_22_desktop_and_44_touch_with_arrow_growth() -> void:
	var block := {
		"k": "table", "table_id": "test.heights", "fixed": true,
		"cols": ["WIDE LABEL", "B"], "col_ids": ["a", "b"], "sortable": [true, true],
		"min_widths": [24.0, 300.0], "text_cols": [0, 1],
		"sort_col": "a", "sort_dir": "desc",
		"rows": [{"cells": ["1", "2"], "sort_keys": [1, 2]}],
	}
	assert_true(WikiTableLayout.head_arrow_below("WIDE LABEL", 24.0, "desc"),
		"the narrow label fixture did not need the arrow below")
	var desk := WikiBodyLayout.build([block], 500.0, false, false)
	var head := _table_row(desk["rows"], "test.heights")
	assert_almost_eq((head["rect"] as Rect2).size.y,
		WikiTableLayout.HEADER_ROW + WikiTableLayout.HEAD_LINE, 0.01,
		"the active narrow header did not grow one text line")
	var row: Dictionary = {}
	for raw in desk["rows"]:
		if str((raw as Dictionary).get("k", "")) == "trow":
			row = raw
			break
	assert_almost_eq((row["rect"] as Rect2).position.y, (head["rect"] as Rect2).end.y, 0.01,
		"the grown header overlapped the first row")
	var another: Dictionary = block.duplicate(true)
	another["sort_col"] = ""
	another["sort_dir"] = ""
	var plain := WikiBodyLayout.build([another], 500.0, false, false)
	assert_almost_eq((_table_row(plain["rows"], "test.heights")["rect"] as Rect2).size.y,
		WikiTableLayout.HEADER_ROW, 0.01, "an unsorted header did not keep 22 units")
	var touch := WikiBodyLayout.build([block], 500.0, false, true)
	assert_almost_eq((_table_row(touch["rows"], "test.heights")["rect"] as Rect2).size.y,
		WikiTableLayout.TOUCH_HEADER, 0.01, "a touch header did not use 44 units")
	assert_eq(WikiTableLayout.TOUCH_HEADER, UiTokens.TAP_H, "the touch header left TAP_H")


func test_sort_header_paints_underline_gold_active_and_skips_non_sortable() -> void:
	var font := UiTheme.bold()
	var label_w: float = font.get_string_size("AGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var narrow: float = label_w + 9.0
	assert_true(WikiTableLayout.head_arrow_below("AGE", narrow, "desc"),
		"the narrow AGE fixture should push its arrow below")
	var node := WikiRow.new()
	add_child(node)
	node.size = Vector2(700.0, 22.0)
	var row := {
		"k": "thead", "abs": false, "cols": ["AGE", "OVR", "NOTE", "ACTION"],
		"widths": [0.15, 0.15, 0.4, 0.3], "text_cols": [2],
		"col_ids": ["age", "ovr", "note", "action"], "sortable": [true, true, true, false],
		"sort_col": "age", "sort_dir": "desc", "rect": Rect2(0, 0, 700, 22),
	}
	node.show_row(row, false)
	var age_label := node.get_node_or_null("Col0") as Label
	assert_not_null(age_label, "the active header label went missing")
	assert_true(age_label.text.contains("▼"), "the active descending header lost its arrow")
	assert_true(age_label.get_theme_color("font_color").is_equal_approx(
		UiTheme.color(&"gold")), "the active header label is not gold")
	var age_rule := node.get_node_or_null("SortRule0") as ColorRect
	assert_not_null(age_rule, "the active header drew no underline")
	assert_true(age_rule.color.is_equal_approx(UiTheme.color(&"gold")),
		"the active underline is not gold")
	var ovr_rule := node.get_node_or_null("SortRule1") as ColorRect
	assert_not_null(ovr_rule, "a sortable inactive header drew no faint underline")
	assert_true(ovr_rule.color.is_equal_approx(Color(UiTheme.color(&"text"), 0.18)),
		"the faint underline colour was wrong")
	assert_null(node.get_node_or_null("SortRule3"), "a non-sortable column drew an underline")
	var narrow_row := {
		"k": "thead", "abs": true, "cols": ["AGE", "OTHER"], "widths": [narrow, 300.0],
		"text_cols": [1], "col_ids": ["age", "other"], "sortable": [true, true],
		"sort_col": "age", "sort_dir": "desc", "rect": Rect2(0, 0, 400, 36),
	}
	node.size = Vector2(400.0, 36.0)
	node.show_row(narrow_row, false)
	var narrow_label := node.get_node_or_null("Col0") as Label
	var narrow_arrow := node.get_node_or_null("Sort0") as Label
	assert_not_null(narrow_label, "the narrow active label vanished")
	assert_not_null(narrow_arrow, "the narrow column did not drop its arrow to a second line")
	assert_eq(narrow_label.text, "AGE", "the narrow label was truncated for the arrow")
	assert_eq(narrow_arrow.text, "▼", "the narrow arrow glyph was wrong")
	assert_gt(narrow_arrow.position.y, narrow_label.position.y,
		"the narrow arrow did not sit below the label")
	node.queue_free()


func test_sort_touch_header_centres_its_label_in_the_44_unit_band() -> void:
	var base := {
		"k": "thead", "abs": false, "cols": ["AGE"], "widths": [1.0], "text_cols": [0],
		"col_ids": ["age"], "sortable": [true], "sort_col": "", "sort_dir": "",
	}
	var desk := WikiRow.new()
	add_child(desk)
	desk.size = Vector2(400.0, 22.0)
	var desk_row: Dictionary = base.duplicate(true)
	desk_row["rect"] = Rect2(0, 0, 400, 22)
	desk.show_row(desk_row, false)
	var desk_label := desk.get_node("Col0") as Label
	var touch := WikiRow.new()
	add_child(touch)
	touch.size = Vector2(400.0, 44.0)
	var touch_row: Dictionary = base.duplicate(true)
	touch_row["rect"] = Rect2(0, 0, 400, 44)
	touch_row["touch"] = true
	touch.show_row(touch_row, false)
	var touch_label := touch.get_node("Col0") as Label
	assert_gt(touch_label.position.y, desk_label.position.y + 5.0,
		"the touch header label was not vertically centred in its taller band")
	desk.queue_free()
	touch.queue_free()


func test_sort_pinned_and_scrolled_headers_hit_their_own_columns() -> void:
	var body := WikiBody.new()
	add_child(body)
	body.size = Vector2(500.0, 300.0)
	var rows: Array = []
	for i in range(4):
		rows.append({
			"cells": ["%d" % (i + 1), "Player %d" % i, "CM", "50", "60"],
			"target": {"page": "player", "id": "p%d" % i}, "club_cell": 1,
			"sort_keys": [i + 1, "Player %d" % i, 50, 60, 70],
		})
	var block := {
		"k": "table", "table_id": "test.pin", "fixed": true, "pinned": 2,
		"cols": ["#", "PLAYER", "POS", "AGE", "OVR"],
		"col_ids": ["num", "player", "pos", "age", "ovr"],
		"sortable": [true, true, true, true, true],
		"min_widths": [40.0, 150.0, 140.0, 140.0, 140.0],
		"text_cols": [1, 2], "rows": rows,
	}
	body.set_page({"blocks": [block], "palette": WikiClubPalette.neutral()}, false)
	body.scroll_x_by(100.0)
	assert_almost_eq(body.scroll_x, 100.0, 0.01, "the fixture did not scroll sideways")
	var head := _table_row(body.rows(), "test.pin")
	var rect: Rect2 = body.head_rect(head)
	var y := rect.position.y + rect.size.y * 0.5
	assert_eq(body.button_id(Vector2(115.0, y)), "wikisort:test.pin:player",
		"the pinned PLAYER header did not answer")
	assert_eq(body.button_id(Vector2(20.0, y)), "wikisort:test.pin:num",
		"the pinned # header did not answer")
	assert_eq(body.button_id(Vector2(200.0, y)), "wikisort:test.pin:pos",
		"a scrolled header partly behind the pinned strip did not answer")
	assert_eq(body.button_id(Vector2(300.0, y)), "wikisort:test.pin:age",
		"a scrolled header did not follow scroll_x")
	assert_eq(body.button_id(Vector2(100.0, y)), "wikisort:test.pin:player",
		"a press in the pinned strip fell to a scrolled column")
	body.queue_free()


func test_sort_non_sortable_header_consumes_a_press_and_never_opens_a_row() -> void:
	var host := _SortTapScreen.new()
	add_child(host)
	host.size = Vector2(500.0, 100.0)
	var body := WikiBody.new()
	host.add_child(body)
	body.size = Vector2(500.0, 100.0)
	host.body = body
	var block := _synthetic_block()
	body.set_page({"blocks": [block], "palette": WikiClubPalette.neutral()}, false)
	assert_gt(body.max_scroll(), 60.0, "the synthetic table does not scroll far enough")
	body.scroll_to(60.0)
	var head := _table_row(body.rows(), "test.table")
	var rect: Rect2 = body.head_rect(head)
	assert_almost_eq(rect.position.y, 0.0, 0.01, "the header did not stick to the body top")
	var widths: Array = head["widths"]
	var x := float(widths[0]) + float(widths[1]) + float(widths[2]) * 0.5
	var point := body.position + Vector2(x, rect.position.y + rect.size.y * 0.5)
	assert_eq(body.button_id(point), "wikisort:test.table:action",
		"the non-sortable header did not name its column")
	assert_false(body.hit(point).is_empty(), "no row sits under the sticky header fixture")
	var input := WikiScreenInput.new(host)
	assert_true(input.tap(point), "the non-sortable header press was not consumed")
	assert_eq(host.pushed, 0, "the non-sortable header opened a row underneath")
	assert_eq(host.last_click, "wikisort:test.table:action",
		"the non-sortable header press went to the wrong door")
	host.queue_free()


func test_sort_squad_header_tap_sorts_persists_and_flips_without_sql() -> void:
	Prefs.save_table_sorts({})
	var season = _season("Sort UI Core")
	wiki.ui_scale = 2.0
	await _open_squad("ENG-MUN1")
	var block := _squad_sort_block()
	assert_eq(str(block.get("table_id", "")), "team.squad", "the squad table lost its id")
	assert_eq((block.get("col_ids", []) as Array).size(), (block.get("cols", []) as Array).size(),
		"the squad column ids do not match its headers")
	var head := _squad_head()
	var content_top: float = float((head["rect"] as Rect2).position.y)
	wiki.body.scroll_to(content_top + 10.0)
	await get_tree().process_frame
	head = _squad_head()
	var rect: Rect2 = wiki.body.head_rect(head)
	assert_almost_eq(rect.position.y, 0.0, 0.01, "the squad header did not stick while scrolled")
	var point := _col_point(head, "ovr")
	assert_eq(wiki.body.button_id(point), "wikisort:team.squad:ovr",
		"the sticky OVR header did not answer in viewport coordinates")
	var saved_scroll: float = wiki.body.scroll
	PLDatabase.query_count = 0
	assert_true(wiki.tap(point), "the OVR header tap was not consumed")
	assert_eq(PLDatabase.query_count, 0, "sorting the squad table ran SQL")
	assert_almost_eq(wiki.body.scroll, saved_scroll, 0.01, "sorting lost the scroll position")
	assert_eq(str(block.get("sort_col", "")), "ovr", "the block did not sort by OVR")
	assert_eq(str(block.get("sort_dir", "")), "desc", "the first press was not high-to-low")
	assert_eq(Prefs.load_table_sorts().get("team.squad", {}), {"col": "ovr", "dir": "desc"},
		"the sort was not saved to prefs")
	assert_true(_descending(_keys_of(block, "ovr")), "the squad rows are not OVR descending")
	head = _squad_head()
	point = _col_point(head, "ovr")
	PLDatabase.query_count = 0
	assert_true(wiki.tap(point), "the second OVR header tap was not consumed")
	assert_eq(PLDatabase.query_count, 0, "flipping the sort ran SQL")
	assert_eq(str(block.get("sort_dir", "")), "asc", "the second press did not flip direction")
	assert_true(_ascending(_keys_of(block, "ovr")), "the squad rows are not OVR ascending")
	assert_eq(Prefs.load_table_sorts().get("team.squad", {}), {"col": "ovr", "dir": "asc"},
		"the flipped sort was not saved")
	season.close()
	Prefs.save_table_sorts({})
	wiki.ui_scale = 1.0
	WikiSquadColumns.reset()


func test_sort_squad_all_columns_carry_typed_keys_and_sort_in_football_order() -> void:
	Prefs.save_table_sorts({})
	var season = _season("Sort UI Keys")
	await _open_squad("ENG-MUN1")
	var cache: Variant = wiki.page_data.get("squad_cache", {})
	var state := WikiSquadColumns.normalize({
		"columns": WikiSquadColumns.all_ids(), "forced": ["note", "status"],
	})
	var table := WikiSquad._table_block(cache, state)
	assert_eq(str(table.get("table_id", "")), "team.squad", "the full squad table lost its id")
	assert_eq(str((table.get("sort_dirs", {}) as Dictionary).get("num", "")), "asc",
		"the squad table lost the shirt-number natural direction")
	assert_eq(str((table.get("sort_dirs", {}) as Dictionary).get("pos", "")), "asc",
		"the squad table lost the position natural direction")
	assert_eq(str((table.get("sort_dirs", {}) as Dictionary).get("expires", "")), "asc",
		"the squad table lost the expiry natural direction")
	var cols: Array = table.get("cols", [])
	var rows: Array = table.get("rows", [])
	assert_gte(rows.size(), 18, "the full squad table lost players")
	for raw in rows:
		var keys: Array = (raw as Dictionary).get("sort_keys", [])
		assert_eq(keys.size(), cols.size(), "a squad row lost aligned sort keys")
	for pair in [["num", "asc"], ["player", "asc"], ["pos", "asc"], ["nat", "asc"],
			["age", "desc"], ["ovr", "desc"], ["cond", "desc"], ["avg5", "desc"],
			["reg", "asc"], ["note", "asc"], ["status", "asc"], ["pac", "desc"],
			["gk_diving", "desc"], ["pot", "desc"], ["apps", "desc"], ["wage", "desc"],
			["expires", "asc"]]:
		_check_column(table, str(pair[0]), str(pair[1]))
	var pac_empties := _count_empty(table, "pac", "desc")
	var gk_empties := _count_empty(table, "gk_diving", "desc")
	assert_gt(pac_empties, 0, "the keeper's outfield face stats were not empty")
	assert_gt(gk_empties, 0, "the outfielders' keeper stats were not empty")
	var iso_seen := false
	for key in _keys_of(table, "expires"):
		if WikiTableSort.is_empty(key):
			continue
		assert_true(WikiTableSort.is_iso_date(str(key)),
			"EXPIRES did not use an ISO sort key: %s" % str(key))
		iso_seen = true
	assert_true(iso_seen, "no contract expiry sort key was found")
	season.close()
	WikiSquadColumns.reset()


func _count_empty(table: Dictionary, col_id: String, dir: String) -> int:
	WikiTableSort.apply_blocks([table], {"team.squad": {"col": col_id, "dir": dir}})
	var idx := (table.get("col_ids", []) as Array).find(col_id)
	var out := 0
	var seen_empty := false
	for raw in table.get("rows", []):
		var key := WikiTableSort.row_key(raw, idx)
		if WikiTableSort.is_empty(key):
			seen_empty = true
			out += 1
		else:
			assert_false(seen_empty, "%s did not keep empties last" % col_id)
	return out


func test_sort_resorting_keeps_vertical_and_horizontal_scroll_without_sql() -> void:
	Prefs.save_table_sorts({})
	var season = _season("Sort UI Scroll")
	await _open_squad("ENG-MUN1")
	wiki.picker.open(wiki)
	wiki.click("squadpick:preset:All Attributes")
	wiki.picker.close()
	await get_tree().process_frame
	assert_gt(wiki.body.scroll_x_max(), 0.0, "the all-attributes squad did not overflow")
	wiki.body.scroll_to(minf(60.0, wiki.body.max_scroll()))
	wiki.body.scroll_x_by(120.0)
	var saved_y: float = wiki.body.scroll
	var saved_x: float = wiki.body.scroll_x
	PLDatabase.query_count = 0
	assert_true(wiki.sync.set_table_sort("team.squad:ovr"),
		"the OVR sort was refused on the wide table")
	assert_eq(PLDatabase.query_count, 0, "re-sorting the wide table ran SQL")
	assert_almost_eq(wiki.body.scroll, saved_y, 0.01, "re-sorting lost the vertical scroll")
	assert_almost_eq(wiki.body.scroll_x, saved_x, 0.01, "re-sorting lost the horizontal scroll")
	assert_eq(str(_squad_sort_block().get("sort_dir", "")), "desc",
		"the wide table did not apply the sort direction")
	season.close()
	WikiSquadColumns.reset()
	Prefs.save_table_sorts({})


func test_sort_picker_hiding_the_sorted_column_falls_back_and_restores_without_sql() -> void:
	Prefs.save_table_sorts({})
	var season = _season("Sort UI Picker")
	await _open_squad("ENG-MUN1")
	var block := _squad_sort_block()
	var builder_ids := _ids_of(block.get("rows", []))
	assert_true(wiki.sync.set_table_sort("team.squad:ovr"), "could not sort by OVR")
	var sorted_ids := _ids_of(block.get("rows", []))
	wiki.picker.open(wiki)
	PLDatabase.query_count = 0
	wiki.picker.press_column(wiki, "ovr")
	assert_eq(PLDatabase.query_count, 0, "hiding OVR ran SQL")
	assert_false((block.get("col_ids", []) as Array).has("ovr"), "OVR was not hidden")
	assert_eq(str(block.get("sort_col", "")), "", "hiding OVR kept the header active")
	assert_eq(str(block.get("sort_dir", "")), "", "hiding OVR kept the direction")
	assert_eq(_ids_of(block.get("rows", [])), builder_ids,
		"hiding the sorted column did not return to builder order")
	assert_eq(Prefs.load_table_sorts().get("team.squad", {}), {"col": "ovr", "dir": "desc"},
		"hiding OVR erased the saved preference")
	PLDatabase.query_count = 0
	wiki.picker.press_column(wiki, "ovr")
	assert_eq(PLDatabase.query_count, 0, "restoring OVR ran SQL")
	assert_eq(str(block.get("sort_col", "")), "ovr", "restoring OVR did not re-apply the sort")
	assert_eq(str(block.get("sort_dir", "")), "desc", "restoring OVR lost the direction")
	assert_eq(_ids_of(block.get("rows", [])), sorted_ids,
		"restoring OVR did not restore the saved order")
	wiki.picker.close()
	season.close()
	WikiSquadColumns.reset()
	Prefs.save_table_sorts({})


func _page_block(table_id: String) -> Dictionary:
	for raw in wiki.page_data.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "table" \
				and str(block.get("table_id", "")) == table_id:
			return block
	return {}


func _head_of(table_id: String) -> Dictionary:
	return _table_row(wiki.body.rows(), table_id)


func test_sort_league_header_toggles_persists_and_keeps_queries() -> void:
	Prefs.save_table_sorts({})
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	var block := _page_block("league.table")
	assert_false(block.is_empty(), "the league table block is missing")
	var baseline := QueryMeter.measured("wiki:league")
	var head := _head_of("league.table")
	var content_top := float((head["rect"] as Rect2).position.y)
	wiki.body.scroll_to(content_top + 10.0)
	await get_tree().process_frame
	head = _head_of("league.table")
	var point := _col_point(head, "pts")
	assert_eq(wiki.body.button_id(point), "wikisort:league.table:pts",
		"the PTS header did not answer")
	PLDatabase.query_count = 0
	assert_true(wiki.tap(point), "the PTS header tap was not consumed")
	assert_eq(PLDatabase.query_count, 0, "sorting the league table ran SQL")
	assert_eq(QueryMeter.measured("wiki:league"), baseline,
		"re-sorting the league table changed the cold-open query count")
	assert_eq(str(block.get("sort_col", "")), "pts", "the league table did not sort by PTS")
	assert_eq(str(block.get("sort_dir", "")), "desc",
		"the first PTS press was not high-to-low")
	assert_true(_descending(_keys_of(block, "pts")), "the league table is not PTS descending")
	assert_eq(Prefs.load_table_sorts().get("league.table", {}), {"col": "pts", "dir": "desc"},
		"the league sort was not saved")
	var point2 := _col_point(_head_of("league.table"), "pts")
	assert_true(wiki.tap(point2), "the second PTS header tap was not consumed")
	assert_eq(str(block.get("sort_dir", "")), "asc", "the second PTS press did not flip direction")
	assert_true(_ascending(_keys_of(block, "pts")), "the league table is not PTS ascending")
	wiki.close()
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	block = _page_block("league.table")
	assert_eq(str(block.get("sort_col", "")), "pts", "the saved league sort did not reapply")
	assert_eq(str(block.get("sort_dir", "")), "asc", "the saved league direction was lost")
	assert_true(_ascending(_keys_of(block, "pts")), "the reopened league table is not PTS ascending")
	wiki.close()
	Prefs.save_table_sorts({})


func test_sort_blank_header_press_is_consumed_without_side_effects() -> void:
	Prefs.save_table_sorts({})
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("tab:RESULTS")
		await get_tree().process_frame
	var block := _page_block("league.results")
	assert_false(block.is_empty(), "the league results block is missing")
	var before: Array = []
	for raw in block.get("rows", []):
		before.append(str(((raw as Dictionary)["cells"] as Array)[1]))
	var head := _head_of("league.results")
	var content_top := float((head["rect"] as Rect2).position.y)
	wiki.body.scroll_to(content_top)
	await get_tree().process_frame
	head = _head_of("league.results")
	var rect: Rect2 = wiki.body.head_rect(head)
	var widths: Array = head["widths"]
	var base_w := float((head["rect"] as Rect2).size.x) - WikiTableLayout.open_space(head)
	var x := (float(widths[0]) + float(widths[1]) + float(widths[2]) * 0.5) * base_w
	var point: Vector2 = wiki.body.position + Vector2(x, rect.position.y + rect.size.y * 0.5)
	assert_eq(wiki.body.button_id(point), "wikisort:league.results:",
		"the blank score header did not name its door")
	var stack_before: int = wiki.stack.size()
	assert_true(wiki.tap(point), "the blank header press was not consumed")
	assert_eq(wiki.stack.size(), stack_before, "the blank header opened a row")
	assert_eq(Prefs.load_table_sorts(), {}, "the blank header wrote a sort preference")
	var after: Array = []
	for raw in block.get("rows", []):
		after.append(str(((raw as Dictionary)["cells"] as Array)[1]))
	assert_eq(after, before, "the blank header reordered the results")
	assert_eq((head.get("col_ids", []) as Array)[2], "", "the blank column id was not empty")
	assert_false(bool((head.get("sortable", []) as Array)[2]),
		"the blank column is sortable in the header")
	wiki.close()


func test_sort_flow_table_headers_hit_by_painted_widths() -> void:
	var body := WikiBody.new()
	add_child(body)
	body.size = Vector2(500.0, 200.0)
	var block := {
		"k": "table", "table_id": "test.flow", "cols": ["A", "B", "C"],
		"col_ids": ["a", "b", "c"], "sortable": [true, true, true],
		"widths": [0.25, 0.25, 0.5], "text_cols": [0, 1, 2],
		"rows": [{"cells": ["1", "2", "3"], "sort_keys": [1, 2, 3]}],
	}
	body.set_page({"blocks": [block], "palette": WikiClubPalette.neutral()}, false)
	var head := _table_row(body.rows(), "test.flow")
	var rect: Rect2 = body.head_rect(head)
	var base_w := float((head["rect"] as Rect2).size.x) - WikiTableLayout.open_space(head)
	var y := rect.position.y + rect.size.y * 0.5
	assert_eq(body.button_id(Vector2(0.1 * base_w, y)), "wikisort:test.flow:a",
		"the first flow header did not answer")
	assert_eq(body.button_id(Vector2(0.3 * base_w, y)), "wikisort:test.flow:b",
		"the second flow header did not follow painted widths")
	assert_eq(body.button_id(Vector2(0.9 * base_w, y)), "wikisort:test.flow:c",
		"the last flow header did not follow painted widths")
	body.queue_free()


class _SortTapScreen:
	extends Control
	var body: WikiBody = null
	var last_click := ""
	var pushed := 0
	var ffp_clear = null
	var picker = null
	var jump = null
	var promote = null

	func design_vp() -> Vector2:
		return size

	func click(id: String) -> void:
		last_click = id

	func push(_page: String, _id: String) -> void:
		pushed += 1



func _radar_seed() -> void:
	PLDatabase.close()
	PLDatabase.cache_dir = TestScratch.dir("cache_test_screen")
	PLDatabase.invalidate_caches()
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	PLDatabase.rows("SELECT 1;")


func _radar_screen_open(player_id: String, touch: bool = false):
	PLDatabase.close()
	PLDatabase.cache_dir = TestScratch.dir("cache_test_screen")
	PLDatabase.invalidate_caches()
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	PLDatabase.rows("SELECT 1;")
	var sheet := Control.new()
	sheet.set_script(load("res://scripts/ui/wiki_screen.gd"))
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	await get_tree().process_frame
	sheet.ui_scale = 2.0
	sheet.touch = touch
	sheet.open(WikiModel.PLAYER, player_id)
	await get_tree().process_frame
	if str(sheet.page_data.get("view", "")) != "SIMPLIFIED":
		sheet.click("attrs:SIMPLIFIED")
		await get_tree().process_frame
	return sheet


func _radar_first(page: Dictionary, kind: String) -> Dictionary:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == kind:
			return block
	return {}


func _radar_legend(page: Dictionary) -> Array:
	var out: Array = []
	for raw in _radar_first(page, "radar").get("legend", []):
		out.append(str((raw as Dictionary).get("label", "")))
	return out


func _radar_polygon_ids(page: Dictionary) -> Array:
	var out: Array = []
	for raw in _radar_first(page, "radar").get("polygons", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func test_radar_controls_keep_scroll_and_transient_state() -> void:
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var sheet = await _radar_screen_open(outfield)
	assert_true(sheet.body.max_scroll() > 80.0, "the player page cannot scroll to test position: vp=%s body=%s content=%s" % [sheet.design_vp(), sheet.body.size, sheet.body.content_height()])
	var travel := minf(180.0, sheet.body.max_scroll())
	sheet.body.scroll_to(travel)
	var stamp := PLDatabase.write_stamp
	Prefs.save_attrs("SIMPLIFIED")
	var prefs_before := FileAccess.get_file_as_string(Prefs.current_path())
	sheet.click("radar:GROUPS")
	assert_eq(str(sheet.radar.mode), WikiRadarState.GROUPS, "the mode door did not switch")
	assert_almost_eq(sheet.body.scroll, travel, 0.5, "switching mode reset the scroll")
	assert_eq(str(_radar_first(sheet.page_data, "radar").get("mode", "")), StatRadar.GROUPS,
		"the page did not rebuild on the group axes")
	sheet.click("radar:FACE")
	assert_eq(str(sheet.radar.mode), WikiRadarState.FACE, "the face door did not switch back")
	sheet.click("radar:SQUAD")
	assert_true(bool(sheet.radar.squad), "the squad door did not toggle on")
	assert_true(_radar_polygon_ids(sheet.page_data).has("squad"), "the squad overlay did not paint")
	assert_almost_eq(sheet.body.scroll, travel, 0.5, "the squad toggle reset the scroll")
	sheet.click("radar:LEAGUE")
	assert_true(bool(sheet.radar.league), "the league door did not toggle on")
	assert_true(_radar_polygon_ids(sheet.page_data).has("league"), "the league overlay did not paint")
	sheet.click("radar:SQUAD")
	assert_false(bool(sheet.radar.squad), "the squad door did not toggle off")
	assert_false(_radar_polygon_ids(sheet.page_data).has("squad"), "the squad polygon survived the toggle")
	sheet.click("attrs:FULL")
	assert_eq(str(sheet.page_data.get("view", "")), "FULL", "the view door did not flip the reading")
	assert_almost_eq(sheet.body.scroll, travel, 0.5, "the view toggle reset the scroll")
	sheet.click("attrs:SIMPLIFIED")
	assert_eq(str(sheet.page_data.get("view", "")), "SIMPLIFIED", "the view door did not flip back")
	assert_almost_eq(sheet.body.scroll, travel, 0.5, "the view toggle reset the scroll")
	sheet.sync.refresh()
	assert_true(bool(sheet.radar.league), "a refresh reset the transient radar state")
	sheet.sync.set_tab("PROFILE")
	assert_true(bool(sheet.radar.league), "a tab switch reset the transient radar state")
	assert_true(sheet.radar.compare_id == "", "a fresh page carried a compare player")
	sheet.body.scroll_to(travel)
	await get_tree().process_frame
	sheet.click("radar:COMPARE")
	sheet.radar_picker.set_query("casemiro")
	sheet.radar_picker.key(KEY_ENTER)
	assert_eq(sheet.radar.compare_id, other, "the compare selection did not stick")
	assert_almost_eq(sheet.body.scroll, travel, 0.5, "the compare selection reset the scroll")
	sheet.click("radar:COMPARE_CLEAR")
	assert_eq(sheet.radar.compare_id, "", "the clear door did not clear the comparison")
	assert_false(_radar_polygon_ids(sheet.page_data).has("compare"),
		"the compare polygon survived clearing")
	assert_eq(PLDatabase.write_stamp, stamp, "radar controls wrote to SQLite")
	assert_eq(FileAccess.get_file_as_string(Prefs.current_path()), prefs_before,
		"radar controls wrote to prefs.cfg")
	sheet.push(WikiModel.TEAM, "ENG-MUN1")
	sheet.back()
	assert_true(sheet.is_open(), "the back step closed the sheet")
	sheet.open(WikiModel.PLAYER, outfield)
	assert_false(bool(sheet.radar.squad) or bool(sheet.radar.league)
		or sheet.radar.compare_id != "", "a new page entry kept transient radar state")
	sheet.state.truncate_to(0)
	assert_eq(str(sheet.radar.mode), WikiRadarState.FACE, "a crumb truncation kept the mode")
	sheet.close()
	assert_eq(str(sheet.radar.mode), WikiRadarState.FACE, "closing kept the transient mode")
	sheet.free()


func test_compare_picker_filters_and_picks_with_escape() -> void:
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var sheet = await _radar_screen_open(outfield)
	var travel := minf(120.0, sheet.body.max_scroll())
	sheet.body.scroll_to(travel)
	sheet.click("radar:COMPARE")
	var picker: WikiRadarPicker = sheet.radar_picker
	assert_true(picker.is_open(), "the compare door did not open the picker")
	var field := picker.field_control()
	assert_not_null(field, "the picker has no LineEdit")
	assert_eq(field.placeholder_text, "SEARCH PLAYERS", "the search placeholder drifted")
	assert_true(field.has_focus(), "the search field did not take keyboard focus")
	var empty := picker.layout(sheet.design_vp())
	assert_true(empty["rows"].is_empty(), "an empty query returned rows")
	picker.set_query("zzzznobody")
	assert_true(picker.items.is_empty(), "a nonsense query matched a player")
	picker.set_query("fernandes")
	var wanted := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	for raw in picker.items:
		assert_ne(str((raw as Dictionary).get("id", "")), wanted,
			"the picker offered the viewed player")
	picker.set_query("casemiro")
	assert_false(picker.items.is_empty(), "the picker found no matching player: count=%d path=%s q=%s" % [EntitySearch.count(), PLDatabase.current_path(), picker.query])
	assert_gte(picker.highlight, 0, "the first match was not highlighted")
	assert_eq(str((picker.items[0] as Dictionary).get("id", "")), other,
		"the picker chose another player")
	assert_ne(str((picker.items[0] as Dictionary).get("caption", "")), "",
		"a picker row lost its caption")
	await get_tree().process_frame
	var built := picker.layout(sheet.design_vp())
	var row: Dictionary = built["rows"][0]
	var hit: Vector2 = (row["rect"] as Rect2).get_center()
	assert_eq(picker.button_at(hit), "radar_pick:pick:%s" % other,
		"the picker row did not answer its own hit")
	picker.key(KEY_DOWN)
	picker.key(KEY_UP)
	picker.key(KEY_ENTER)
	assert_eq(sheet.radar.compare_id, other, "Enter did not select the highlighted row")
	assert_false(picker.is_open(), "Enter did not close the picker")
	assert_true(_radar_legend(sheet.page_data).has("vs CASEMIRO"),
		"the selected comparison did not reach the legend")
	assert_almost_eq(sheet.body.scroll, travel, 0.5, "the picker selection reset the scroll")
	sheet.click("radar:COMPARE")
	picker.set_query("casemiro")
	sheet.key(KEY_ESCAPE)
	assert_false(picker.is_open(), "Escape did not close the picker")
	assert_eq(sheet.radar.compare_id, other, "Escape changed the current comparison")
	sheet.click("radar:COMPARE")
	assert_true(picker.is_open(), "the compare door could not reopen the picker")
	picker.set_query("casemiro")
	sheet.click("radar_pick:close")
	assert_false(picker.is_open(), "the close door did not close the picker")
	assert_eq(sheet.radar.compare_id, other, "the close door changed the comparison")
	sheet.click("radar:COMPARE")
	assert_eq(sheet.button_at(Vector2(1.0, 1.0)), "radar_pick:outside",
		"an outside tap did not report the outside door")
	sheet.click("radar_pick:outside")
	assert_false(picker.is_open(), "an outside tap did not close the picker")
	assert_eq(sheet.radar.compare_id, other, "an outside tap changed the comparison")
	sheet.click("radar:COMPARE")
	var again := picker.layout(sheet.design_vp())
	var again_row: Dictionary = again["rows"][0] if not picker.items.is_empty() else {}
	if not again_row.is_empty():
		sheet.click(str(picker.button_at((again_row["rect"] as Rect2).get_center())))
		assert_false(picker.is_open(), "a row tap did not close the picker")
	sheet.free()


func test_compare_picker_blocks_body_and_meets_touch_targets() -> void:
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var sheet = await _radar_screen_open(outfield, true)
	sheet.sync.relayout(false)
	await get_tree().process_frame
	sheet.click("radar:COMPARE")
	var picker: WikiRadarPicker = sheet.radar_picker
	assert_true(picker.is_open(), "the compare door did not open on touch")
	picker.set_query("casemiro")
	var built := picker.layout(sheet.design_vp())
	assert_almost_eq(float(built["row_h"]), 44.0, 0.01, "a touch row is under 44 units")
	assert_almost_eq((built["field"] as Rect2).size.y, 44.0, 0.01,
		"the touch search field is under 44 units")
	assert_almost_eq((built["close"] as Rect2).size.y, 44.0, 0.01,
		"the touch close door is under 44 units")
	assert_gte((built["panel"] as Rect2).position.y,
		WikiHeader.body_for(sheet).position.y - 0.01, "the panel left the body top")
	assert_lte((built["panel"] as Rect2).end.y, WikiHeader.body_for(sheet).end.y + 0.01,
		"the panel ran past the body bottom")
	assert_lte((built["panel"] as Rect2).size.x, 560.01, "the panel passed its width cap")
	var before: float = sheet.body.scroll
	sheet.scroll_by(-80.0)
	assert_eq(sheet.body.scroll, before, "the picker let the body scroll while open")
	var point: Vector2 = sheet.body.position + Vector2(20.0, 20.0)
	assert_false(sheet.tap(point), "the picker let a body tap through")
	sheet.click("attrs:FULL")
	assert_eq(str(sheet.page_data.get("view", "")), "SIMPLIFIED", "the picker let a page door fire")
	picker.scroll_by(-40.0)
	sheet.click("radar_pick:field")
	assert_true(picker.is_open(), "focusing the field closed the picker")
	await get_tree().process_frame
	picker.close()
	assert_eq(str(sheet.page_data.get("view", "")), "SIMPLIFIED",
		"the touch picker changed the view preference")
	sheet.free()


func test_compare_picker_blocks_horizontal_and_shift_wheel_scrolling() -> void:
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var sheet = await _radar_screen_open(outfield)
	sheet.click("radar:COMPARE")
	var picker: WikiRadarPicker = sheet.radar_picker
	assert_true(picker.is_open(), "the compare door did not open the picker")
	var body: WikiBody = sheet.body
	body._hscroll_max = 360.0
	body.scroll_x = 60.0
	var before_y: float = body.scroll
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_WHEEL_LEFT
	left.pressed = true
	assert_false(sheet.wheel(left),
		"a horizontal wheel was handled while the compare picker was open")
	assert_almost_eq(body.scroll_x, 60.0, 0.01,
		"a horizontal wheel scrolled the body while the compare picker was open")
	var shift := InputEventMouseButton.new()
	shift.button_index = MOUSE_BUTTON_WHEEL_DOWN
	shift.pressed = true
	shift.shift_pressed = true
	assert_false(sheet.wheel(shift),
		"a Shift wheel was handled while the compare picker was open")
	assert_almost_eq(body.scroll_x, 60.0, 0.01,
		"a Shift wheel scrolled the body horizontally while the compare picker was open")
	assert_almost_eq(body.scroll, before_y, 0.01,
		"a Shift wheel scrolled the body vertically while the compare picker was open")
	picker.close()
	var moved: bool = bool(sheet.wheel(left))
	assert_true(moved, "closing the picker broke horizontal wheel scrolling")
	assert_lt(body.scroll_x, 60.0, "a horizontal wheel no longer scrolled the body")
	sheet.free()


func _painted_screen(vp: Vector2, touch: bool) -> Dictionary:
	var sv := SubViewport.new()
	sv.size = Vector2i(int(vp.x), int(vp.y))
	add_child(sv)
	var screen := WikiScreen.new()
	sv.add_child(screen)
	screen.size = vp
	screen.ui_scale = 1.0
	screen.touch = touch
	return {"sv": sv, "screen": screen}


func _drop_painted(holder: Dictionary) -> void:
	var sv: SubViewport = holder["sv"]
	var screen: WikiScreen = holder["screen"]
	if is_instance_valid(screen):
		screen.close()
	if is_instance_valid(sv):
		sv.queue_free()


func _visible_label_for(view: WikiChromeView, full: String) -> Label:
	if full == "":
		return null
	for raw in view._labels.items:
		var label := raw as Label
		if not label.visible or label.text == "":
			continue
		if label.text == full:
			return label
		if label.text.ends_with("…"):
			var stem := label.text.trim_suffix("…").strip_edges()
			if stem != "" and full.begins_with(stem):
				return label
	return null


func _visible_label_after(view: WikiChromeView, origin: Label) -> Label:
	for raw in view._labels.items:
		var label := raw as Label
		if not label.visible or label.text == "" or label == origin:
			continue
		if absf(label.position.y - origin.position.y) > 0.5:
			continue
		if label.position.x > origin.position.x + 0.5:
			return label
	return null


func _label_in_rect(view: WikiChromeView, full: String, rect: Rect2) -> Label:
	if full == "":
		return null
	for raw in view._labels.items:
		var label := raw as Label
		if not label.visible or label.text == "":
			continue
		if not rect.grow(0.5).has_point(label.position):
			continue
		if label.text == full:
			return label
		if label.text.ends_with("…"):
			var stem := label.text.trim_suffix("…").strip_edges()
			if stem != "" and full.begins_with(stem):
				return label
	return null


func _visible_label_count(view: WikiChromeView, text: String) -> int:
	var n := 0
	for raw in view._labels.items:
		var label := raw as Label
		if label.visible and label.text == text:
			n += 1
	return n


func _glyph_box(label: Label) -> Rect2:
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	if font == null:
		return Rect2(label.position, Vector2(label.size.x, float(px) * 1.2))
	var w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return Rect2(label.position.x, label.position.y, w,
		font.get_ascent(px) + font.get_descent(px))


func _crumb_doors(screen: WikiScreen) -> Array:
	var out: Array = []
	for raw in screen.buttons:
		var b: Dictionary = raw
		var id := str(b["id"])
		if not id.begins_with("crumb:"):
			continue
		var r: Rect2 = b["rect"]
		out.append({"id": id, "index": int(id.substr(6)), "rect": r})
	return out


func _button_rect(screen: WikiScreen, id: String) -> Rect2:
	for raw in screen.buttons:
		var b: Dictionary = raw
		if str(b["id"]) == id:
			var r: Rect2 = b["rect"]
			return r
	return Rect2()


func _assert_header_bands(screen: WikiScreen, vp: Vector2, m: Dictionary,
		has_crumbs: bool) -> void:
	var view: WikiChromeView = screen.chrome
	var band: Rect2 = WikiNavBand.band_rect_at(screen, vp)
	assert_almost_eq(band.position.y, float(m["head"]), 0.5,
		"the nav band did not start at the measured header")
	var body: Rect2 = WikiHeader.body_for(screen)
	assert_almost_eq(body.position.y, band.end.y, 0.5,
		"the page body did not start under the nav band")
	var eyebrow: Label = _visible_label_for(view, str(screen.page_data.get("eyebrow", "")))
	var title: Label = _visible_label_for(view, str(screen.page_data.get("title", "")))
	var sub: Label = _visible_label_for(view, str(screen.page_data.get("subtitle", "")))
	assert_not_null(eyebrow, "the header painted no eyebrow")
	assert_not_null(title, "the header painted no title")
	assert_not_null(sub, "the header painted no subtitle")
	var eye_box: Rect2 = _glyph_box(eyebrow)
	var title_box: Rect2 = _glyph_box(title)
	var sub_box: Rect2 = _glyph_box(sub)
	assert_gte(eye_box.position.y, float(m["top_end"]) + 8.0 - 0.01,
		"the eyebrow crowded the top chrome")
	assert_gte(title_box.position.y - eye_box.end.y, 8.0 - 0.01,
		"the title crowded the eyebrow")
	var title_bottom: float = maxf(title_box.end.y,
		float(m["title_y"]) + WikiHeader.TITLE_SWATCH_BOTTOM)
	assert_gte(sub_box.position.y - title_bottom, 8.0 - 0.01,
		"the subtitle crowded the title")
	assert_lte(sub_box.end.x, vp.x - ResponsiveGrid.MARGIN + 0.5,
		"the subtitle ran past the right edge of the page column")
	var snap := str(screen.page_data.get("snapshot", ""))
	if snap != "":
		var date_label: Label = _visible_label_after(view, sub)
		assert_not_null(date_label, "the header dropped its snapshot date")
		var date_box: Rect2 = _glyph_box(date_label)
		assert_gte(date_box.position.x - sub_box.end.x, 8.0 - 0.01,
			"the snapshot date crowded the subtitle")
		assert_lte(date_box.end.x, vp.x - ResponsiveGrid.MARGIN + 0.5,
			"the snapshot date ran past the right edge of the page column")
	var lane_bottom: float = sub_box.end.y
	if has_crumbs:
		var doors: Array = _crumb_doors(screen)
		assert_gte(doors.size(), 1, "the breadcrumb trail painted no pills")
		assert_gte(float(m["crumb_top"]) - sub_box.end.y, 8.0 - 0.01,
			"the breadcrumb row crowded the subtitle")
		for raw in doors:
			var door: Dictionary = raw
			var r: Rect2 = door["rect"]
			assert_almost_eq(r.position.y, float(m["crumb_top"]), 0.5,
				"a crumb pill left the crumb band")
			assert_almost_eq(r.size.y, float(m["crumb_h"]), 0.5,
				"a crumb pill painted the wrong height")
			assert_gte(r.position.x, ResponsiveGrid.MARGIN - 0.01,
				"a crumb pill left the page column")
			assert_lte(r.end.x, vp.x - ResponsiveGrid.MARGIN + 0.5,
				"a crumb pill ran past the right edge of the page column")
			assert_gte(float(m["head"]) - 6.0 - r.end.y, 8.0 - 0.01,
				"a crumb pill crowded the header divider")
			assert_gte(band.position.y - r.end.y, 14.0 - 0.01,
				"a crumb pill crowded the band below the header")
			var entry: Dictionary = screen.crumb_pages()[int(door["index"])]
			var crumb_label: Label = _label_in_rect(view,
				WikiModel.label(str(entry["page"]), str(entry["id"])), r)
			assert_not_null(crumb_label, "a crumb pill painted no label")
			var lb: Rect2 = _glyph_box(crumb_label)
			assert_gte(lb.position.x, r.position.x + 10.0,
				"a crumb label crowded its left edge")
			assert_lte(lb.end.x, r.end.x - 10.0,
				"a crumb label crowded its right edge")
			assert_gte(lb.position.y, r.position.y - 0.01,
				"a crumb label crowded the top of its pill")
			assert_lte(lb.end.y, r.end.y + 0.01,
				"a crumb label crowded the bottom of its pill")
			var cfont: Font = crumb_label.get_theme_font("font")
			var cpx: int = crumb_label.get_theme_font_size("font_size")
			var baseline: float = crumb_label.position.y + cfont.get_ascent(cpx)
			assert_almost_eq(baseline, float(m["crumb_top"]) + WikiHeaderCrumbs.row_base(
				float(m["crumb_h"]), WikiHeaderCrumbs.SIZE), 0.25,
				"a crumb label did not centre on the row baseline")
			lane_bottom = maxf(lane_bottom, r.end.y)
	else:
		assert_eq(_crumb_doors(screen).size(), 0, "a depth-1 header painted breadcrumb pills")
	assert_gte(float(m["head"]) - 6.0 - lane_bottom, 8.0 - 0.01,
		"the header divider crowded the last band")
	assert_gte(band.position.y - lane_bottom, 8.0 - 0.01,
		"the band below the header crowded the last header band")


func _assert_nav_aligned(screen: WikiScreen, vp: Vector2, head: float) -> void:
	var band: Rect2 = WikiNavBand.band_rect_at(screen, vp)
	assert_almost_eq(band.position.y, head, 0.5,
		"the nav band did not start at the measured header")
	var body: Rect2 = WikiHeader.body_for(screen)
	assert_almost_eq(body.position.y, band.end.y, 0.5,
		"the page body did not start under the nav band")
	var picker: Dictionary = WikiSquadPickerLayout.build(screen,
		WikiSquadColumns.default_state(), 0.0, vp)
	assert_almost_eq((picker["panel"] as Rect2).position.y, body.position.y, 0.5,
		"the squad picker did not start under the header")
	var rows: Array = WikiJump.sections(screen)
	var opened := false
	if rows.size() >= 2:
		opened = screen.jump.open(screen)
	if not opened:
		screen.jump._screen = screen
	var jump: Dictionary = screen.jump.layout(vp)
	assert_almost_eq((jump["panel"] as Rect2).position.y, body.position.y, 0.5,
		"the jump panel did not start under the header")
	if opened:
		screen.jump.close()
	else:
		screen.jump._screen = null


func test_the_non_compact_header_bands_clear_each_other() -> void:
	var configs := [
		[Vector2(1649.0, 900.0), false, 1.0, 168.0, 182.0],
		[Vector2(1600.0, 900.0), false, 1.0, 168.0, 182.0],
		[Vector2(1649.0, 900.0), false, 2.0, 168.0, 195.0],
		[Vector2(411.0, 914.0), true, 1.0, 168.0, 210.0],
	]
	for raw in configs:
		var cfg: Array = raw
		var vp: Vector2 = cfg[0]
		var touch: bool = cfg[1]
		var density: float = cfg[2]
		TestUiGridProbe.sync(density)
		var m: Dictionary = WikiHeader.metrics(vp, false, touch, false, false)
		assert_almost_eq(float(m["head"]), float(cfg[3]), 0.01,
			"the depth-1 header height moved at %s density %s touch %s" % [vp, density, touch])
		var top_end: float = float(m["top_end"])
		var top_pattern: float = maxf(WikiHeader.DOOR_Y
			+ (UiChrome.TAP_H if touch else WikiHeader.DESKTOP_DOOR_H), 44.0)
		assert_almost_eq(top_end, top_pattern, 0.01,
			"the top chrome bar height moved at %s" % vp)
		var eyebrow_top: float = float(m["eyebrow_top"])
		var eyebrow_bottom: float = float(m["eyebrow_bottom"])
		var title_top: float = float(m["title_top"])
		var title_bottom: float = float(m["title_bottom"])
		var sub_top: float = float(m["sub_top"])
		var sub_bottom: float = float(m["sub_bottom"])
		assert_gte(eyebrow_top - top_end, 8.0 - 0.01,
			"the eyebrow crowded the top chrome at %s" % vp)
		assert_gte(title_top - eyebrow_bottom, 8.0 - 0.01,
			"the title crowded the eyebrow at %s" % vp)
		assert_gte(sub_top - title_bottom, 8.0 - 0.01,
			"the subtitle crowded the title at %s" % vp)
		assert_almost_eq(float(m["sub_bottom"]), sub_bottom, 0.01,
			"the subtitle metrics drifted at %s" % vp)
		assert_almost_eq(float(m["head"]), maxf(168.0, ceilf(sub_bottom + 14.0)), 0.01,
			"the depth-1 header stopped matching the stack at %s" % vp)
		var mc: Dictionary = WikiHeader.metrics(vp, false, touch, false, true)
		var crumb_top: float = float(mc["crumb_top"])
		var crumb_h: float = float(mc["crumb_h"])
		var crumb_pattern: float = WikiHeaderCrumbs.pill_height(24.0, touch)
		assert_almost_eq(crumb_top - sub_bottom, 8.0, 0.01,
			"the crumb row crowded the subtitle at %s" % vp)
		assert_almost_eq(crumb_h, crumb_pattern, 0.01,
			"the crumb row height drifted at %s" % vp)
		assert_gte(crumb_h, 44.0 if touch else 24.0,
			"the crumb row shrank below its floor at %s" % vp)
		assert_almost_eq(float(mc["head"]), float(cfg[4]), 0.01,
			"the depth-2 header height moved at %s density %s touch %s" % [vp, density, touch])
		assert_gte(float(mc["head"]) - 6.0 - crumb_top - crumb_h, 8.0 - 0.01,
			"the crumbs crowded the header divider at %s" % vp)
		assert_gte(float(mc["head"]) - crumb_top - crumb_h, 14.0 - 0.01,
			"the crumbs crowded the band below the header at %s" % vp)
		assert_false(bool(mc["compact"]), "the header turned compact at %s" % vp)
	TestUiGridProbe.sync(1.0)
	var desk: Dictionary = WikiHeader.metrics(Vector2(1649.0, 900.0), false, false, false, true)
	assert_almost_eq(float(desk["eyebrow_y"]), 62.0, 0.01, "the desktop eyebrow moved")
	assert_almost_eq(float(desk["title_y"]), 106.0, 0.01, "the desktop title moved")
	assert_almost_eq(float(desk["sub_y"]), 133.0, 0.01, "the desktop subtitle moved")
	assert_almost_eq(float(desk["head"]), 182.0, 0.01, "the desktop depth-2 header moved")


func test_the_encyclopedia_header_paints_separate_bands_on_desktop() -> void:
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		wiki.touch = false
		wiki.ui_scale = 1.0
		wiki.open(WikiModel.LEAGUE, "")
		WikiHeaderPaint.paint(wiki)
		var vp: Vector2 = wiki.design_vp()
		assert_almost_eq(vp.x, 1600.0, 0.5, "the desktop test viewport moved")
		var m1: Dictionary = WikiHeader.metrics(vp, false, false, false, false)
		assert_almost_eq(float(m1["head"]), 168.0, 0.01,
			"the depth-1 desktop header moved at density %s" % density)
		assert_false(_crumb_doors(wiki).size() > 0,
			"a root page painted breadcrumb doors at density %s" % density)
		_assert_header_bands(wiki, vp, m1, false)
		wiki.push(WikiModel.TEAM, "ENG-MUN1")
		WikiHeaderPaint.paint(wiki)
		var m_team: Dictionary = WikiHeader.metrics(vp, false, false, false, true)
		_assert_header_bands(wiki, vp, m_team, true)
		wiki.push(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
		WikiHeaderPaint.paint(wiki)
		var m2: Dictionary = WikiHeader.metrics(vp, false, false, false, true)
		var want_head: float = 182.0 if density == 1.0 else 195.0
		assert_almost_eq(float(m2["head"]), want_head, 0.01,
			"the depth-2 desktop header height moved at density %s" % density)
		var doors: Array = _crumb_doors(wiki)
		assert_eq(doors.size(), 2,
			"the depth-2 breadcrumb trail lost an ancestor pill at density %s" % density)
		_assert_header_bands(wiki, vp, m2, true)
		assert_gte(_visible_label_count(wiki.chrome, "›"), 2,
			"the breadcrumb row lost its separators at density %s" % density)
	TestUiGridProbe.sync(1.0)
	wiki.open(WikiModel.LEAGUE, "")
	wiki.touch = false
	wiki.ui_scale = 1.0


func test_the_portrait_touch_header_keeps_44_unit_crumb_pills() -> void:
	TestUiGridProbe.sync(1.0)
	var vp := Vector2(411.0, 914.0)
	var holder := _painted_screen(vp, true)
	var screen: WikiScreen = holder["screen"]
	screen.open(WikiModel.LEAGUE, "")
	screen.push(WikiModel.TEAM, "ENG-MUN1")
	screen.push(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	WikiHeaderPaint.paint(screen)
	assert_almost_eq(screen.design_vp().x, 411.0, 0.5, "the portrait viewport moved")
	assert_false(WikiHeader.compact(screen), "the portrait phone fell into compact mode")
	var m: Dictionary = WikiHeader.metrics(vp, false, true, false, true)
	assert_almost_eq(float(m["head"]), 210.0, 0.01, "the portrait touch header moved")
	assert_almost_eq(float(m["crumb_h"]), 44.0, 0.01,
		"the portrait touch crumb row is not 44 units")
	_assert_header_bands(screen, vp, m, true)
	for raw in _crumb_doors(screen):
		var r: Rect2 = (raw as Dictionary)["rect"]
		assert_almost_eq(r.size.y, 44.0, 0.01, "a portrait touch crumb pill is not 44 units tall")
	var sub: Label = _visible_label_for(screen.chrome, str(screen.page_data.get("subtitle", "")))
	assert_not_null(sub, "the portrait header painted no subtitle")
	assert_lte(_glyph_box(sub).end.x, vp.x - ResponsiveGrid.MARGIN + 0.5,
		"the portrait subtitle ran past the page column")
	var lane: Rect2 = WikiNavBand.band_rect_at(screen, vp)
	assert_almost_eq(lane.position.y, float(m["head"]), 0.5,
		"the portrait jump band drifted from the header")
	assert_almost_eq(WikiHeader.body_for(screen).position.y, lane.end.y, 0.5,
		"the portrait body drifted from the jump band")
	_assert_nav_aligned(screen, vp, float(m["head"]))
	_drop_painted(holder)
	TestUiGridProbe.sync(1.0)


func test_a_deep_breadcrumb_trail_keeps_its_most_recent_pills() -> void:
	TestUiGridProbe.sync(1.0)
	var vp := Vector2(411.0, 914.0)
	var holder := _painted_screen(vp, true)
	var screen: WikiScreen = holder["screen"]
	screen.open(WikiModel.LEAGUE, "")
	for club in ["ENG-MUN1", "ENG-MCI1", "ENG-ARS1", "ENG-CHE1", "ENG-LIV1",
			"ENG-IPS1", "ENG-TOT1", "ENG-BUR1"]:
		screen.push(WikiModel.TEAM, str(club))
	WikiHeaderPaint.paint(screen)
	var trail: Array = screen.crumb_pages()
	assert_gte(trail.size(), 8, "the deep trail did not grow")
	var doors: Array = _crumb_doors(screen)
	assert_gte(doors.size(), 1, "the deep trail painted no crumb pills")
	assert_lt(doors.size(), trail.size(), "the deep trail did not collapse on the portrait page")
	assert_eq(_visible_label_count(screen.chrome, "…"), 1,
		"the collapsed trail lost its truncation cue")
	var first_index: int = trail.size() - doors.size()
	for j in range(doors.size()):
		var door: Dictionary = doors[j]
		assert_eq(int(door["index"]), first_index + j,
			"the collapsed trail dropped a recent ancestor out of order")
		var r: Rect2 = door["rect"]
		assert_almost_eq(r.position.y, float(WikiHeader.metrics(vp, false, true, false,
			true)["crumb_top"]), 0.5, "a collapsed crumb pill left the crumb band")
		assert_gte(r.position.x, ResponsiveGrid.MARGIN - 0.01,
			"a collapsed crumb pill left the page column")
		assert_lte(r.end.x, vp.x - ResponsiveGrid.MARGIN + 0.5,
			"a collapsed crumb pill ran past the right edge")
		if j > 0:
			var prev: Rect2 = (doors[j - 1] as Dictionary)["rect"]
			assert_lte(prev.end.x, r.position.x + 0.01, "two crumb pills overlapped")
	var pick: Dictionary = doors[doors.size() - 1]
	var pick_index: int = int(pick["index"])
	var want: Dictionary = trail[pick_index]
	screen.click(str(pick["id"]))
	assert_eq(screen.stack.size(), pick_index + 1,
		"a collapsed crumb click did not walk back to its original stack depth")
	assert_eq(str(screen.current()["page"]), str(want["page"]),
		"a collapsed crumb click opened the wrong page kind")
	assert_eq(str(screen.current()["id"]), str(want["id"]),
		"a collapsed crumb click opened the wrong page id")
	_drop_painted(holder)
	TestUiGridProbe.sync(1.0)


func test_an_extra_long_crumb_pill_fits_the_page_column() -> void:
	TestUiGridProbe.sync(1.0)
	var font: Font = UiTheme.bold()
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var trail: Array = [{"page": WikiModel.PLAYER, "id": player_id}]
	var plan: Dictionary = WikiHeaderCrumbs.plan(trail, font, 50.0)
	assert_false(bool(plan["cue"]), "a single crumb claimed hidden ancestors")
	var pills: Array = plan["pills"]
	assert_eq(pills.size(), 1, "the extra-long single crumb was dropped")
	var pill: Dictionary = pills[0]
	assert_lte(float(pill["width"]), 50.0 + 0.01,
		"the extra-long crumb pill ran past the remaining room")
	assert_ne(str(pill["label"]), WikiModel.label(WikiModel.PLAYER, player_id),
		"the extra-long crumb label was not fitted to the remaining room")
	TestUiGridProbe.sync(1.0)


func test_the_nav_band_picker_and_jump_start_under_the_measured_header() -> void:
	TestUiGridProbe.sync(1.0)
	wiki.touch = false
	wiki.ui_scale = 1.0
	wiki.search.state.expanded = false
	wiki.search.blur()
	wiki.open(WikiModel.LEAGUE, "")
	WikiHeaderPaint.paint(wiki)
	var vp: Vector2 = wiki.design_vp()
	_assert_nav_aligned(wiki, vp, 168.0)
	wiki.push(WikiModel.TEAM, "ENG-MUN1")
	wiki.push(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	WikiHeaderPaint.paint(wiki)
	var m: Dictionary = WikiHeader.metrics(vp, false, false, false, true)
	assert_almost_eq(float(m["head"]), 182.0, 0.01, "the depth-2 header height moved")
	_assert_nav_aligned(wiki, vp, float(m["head"]))
	wiki.open(WikiModel.LEAGUE, "")
	wiki.touch = false
	wiki.ui_scale = 1.0


func _bar_row(slot: String) -> Dictionary:
	for raw in wiki.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) == "bar" and str(row.get("slot_key", "")) == slot:
			return row
	return {}


func _drawer_rows() -> Array:
	var out: Array = []
	for raw in wiki.body.rows():
		if str((raw as Dictionary).get("k", "")) == "drawer":
			out.append(raw)
	return out


func _drawer_for(slot: String, screen: WikiScreen = null) -> Dictionary:
	var target: WikiScreen = screen if screen != null else wiki
	for raw in target.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) == "drawer" and str(row.get("slot_key", "")) == slot:
			return row
	return {}


func test_a_scale_bar_toggles_one_drawer_without_sql_and_keeps_scroll() -> void:
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	var bar := _bar_row("club:style_press")
	assert_false(bar.is_empty(), "the club page laid out no press bar")
	var target: float = maxf((bar["rect"] as Rect2).position.y - 20.0, 0.0)
	wiki.body.scroll_to(target)
	PLDatabase.query_count = 0
	var before: float = wiki.body.scroll
	wiki.click("bar:toggle:club:style_press")
	assert_eq(str(wiki.state.open_bar), "club:style_press",
		"the bar toggle did not open the drawer")
	assert_eq(PLDatabase.query_count, 0, "opening a bar drawer ran SQL")
	var rows: Array = wiki.body.rows()
	var index := -1
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if str(row.get("k", "")) == "bar" \
				and str(row.get("slot_key", "")) == "club:style_press":
			index = i
			break
	assert_gte(index, 0, "the open bar went missing from the layout")
	assert_true(bool((rows[index] as Dictionary)["open"]),
		"the bar did not mark itself open")
	var drawers := _drawer_rows()
	assert_eq(drawers.size(), 1, "the page did not keep exactly one drawer")
	var drawer: Dictionary = drawers[0]
	assert_eq(str(drawer["slot_key"]), "club:style_press",
		"the drawer opened for another slot")
	assert_almost_eq((drawer["rect"] as Rect2).position.y,
		(rows[index]["rect"] as Rect2).end.y, 0.01,
		"the drawer did not sit directly beneath the bar")
	assert_true(str(drawer["detail"]).contains("Press reach:"),
		"the drawer lost its live press note")
	assert_almost_eq(wiki.body.scroll, before, 0.5,
		"opening a visible drawer moved the scroll")
	wiki.click("bar:toggle:club:style_line")
	assert_eq(str(wiki.state.open_bar), "club:style_line",
		"a second bar did not take over the drawer")
	assert_eq(_drawer_rows().size(), 1, "two drawers opened at once")
	wiki.click("bar:toggle:club:style_line")
	assert_eq(str(wiki.state.open_bar), "", "toggling the bar again did not close it")
	assert_eq(_drawer_rows().size(), 0, "the closed drawer stayed laid out")
	assert_eq(PLDatabase.query_count, 0, "toggling bar drawers ran SQL")
	wiki.open(WikiModel.LEAGUE, "")


func test_a_tap_opens_the_bar_drawer_and_the_close_control_closes_it() -> void:
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	var bar := _bar_row("club:style_press")
	assert_false(bar.is_empty(), "the club page lost its press bar")
	var rect: Rect2 = bar["rect"]
	wiki.body.scroll_to(maxf(rect.position.y - 12.0, 0.0))
	var point: Vector2 = wiki.body.position + rect.position \
		+ Vector2(rect.size.x - 24.0, 10.0) - Vector2(0.0, wiki.body.scroll)
	assert_true(wiki.tap(point), "the bar row did not answer a tap")
	assert_eq(str(wiki.state.open_bar), "club:style_press",
		"the tap did not open the press drawer")
	var drawer := _drawer_for("club:style_press")
	assert_false(drawer.is_empty(), "the tapped bar laid out no drawer")
	var close: Rect2 = drawer["close"]
	var close_point: Vector2 = wiki.body.position + (drawer["rect"] as Rect2).position \
		+ close.position + close.size * 0.5 - Vector2(0.0, wiki.body.scroll)
	assert_true(wiki.tap(close_point), "the drawer close control did not answer a tap")
	assert_eq(str(wiki.state.open_bar), "", "the close control did not collapse the drawer")
	wiki.open(WikiModel.LEAGUE, "")


func _tap_bar_fraction(slot: String, fraction: float) -> bool:
	var bar := _bar_row(slot)
	if bar.is_empty():
		return false
	var rect: Rect2 = bar["rect"]
	wiki.body.scroll_to(clampf(rect.position.y - 40.0, 0.0, wiki.body.max_scroll()))
	await get_tree().process_frame
	bar = _bar_row(slot)
	if bar.is_empty():
		return false
	rect = bar["rect"]
	var content: Vector2 = rect.position + Vector2(rect.size.x * fraction, rect.size.y * 0.5)
	return wiki.tap(wiki.body.position + content - Vector2(0.0, wiki.body.scroll))


func _statcard_count() -> int:
	var count := 0
	for raw in wiki.body.rows():
		if str((raw as Dictionary).get("k", "")) == "statcard":
			count += 1
	return count


func test_tactical_bars_keep_one_drawer_and_open_the_match_drawer_on_the_right() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.stat_hub_available = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_bar_fraction("club:style_press", 0.92),
		"the press bar's right half did not answer a tap")
	assert_eq(str(wiki.state.open_bar), "club:style_press",
		"tapping the right half did not open the match-effect drawer")
	assert_true(wiki.state.stat_expanded.is_empty(),
		"the right half opened a stat card instead of the match-effect drawer")
	assert_eq(_statcard_count(), 0, "the right half laid out a stat card")
	assert_eq(_drawer_rows().size(), 1, "the match-effect drawer did not open alone")
	assert_true(await _tap_bar_fraction("club:style_press", 0.2),
		"the press bar's left half did not answer a tap")
	assert_true(str(wiki.state.stat_expanded.get("metric", "")) == "club.style_press",
		"the left half did not open the press stat card")
	assert_eq(str(wiki.state.open_bar), "", "opening a stat card kept the match drawer open")
	assert_eq(_drawer_rows().size(), 0, "a match drawer stayed laid out under the stat card")
	assert_eq(_statcard_count(), 1, "the stat card did not open alone")
	assert_true(await _tap_bar_fraction("club:style_tempo", 0.92),
		"the tempo bar's right half did not answer a tap")
	assert_eq(str(wiki.state.open_bar), "club:style_tempo",
		"the right half did not switch to the tempo match drawer")
	assert_true(wiki.state.stat_expanded.is_empty(),
		"opening the match drawer kept the stat card open")
	assert_eq(_statcard_count(), 0, "the stat card stayed laid out beside the match drawer")
	assert_eq(_drawer_rows().size(), 1, "two drawers opened at once")
	wiki.open(WikiModel.LEAGUE, "")


func _tap_cell_point(found: Dictionary) -> Vector2:
	var row: Dictionary = found["row"]
	var cell: Dictionary = found["cell"]
	var local: Rect2 = cell["rect"]
	var content: Vector2 = (row["rect"] as Rect2).position + local.position + local.size * 0.5
	return wiki.body.position + content - Vector2(0.0, wiki.body.scroll)


func _cell_rect(found: Dictionary) -> Rect2:
	var row: Dictionary = found["row"]
	var local: Rect2 = (found["cell"] as Dictionary)["rect"]
	var base: Rect2 = row["rect"]
	return Rect2(base.position + local.position, local.size)


func test_opening_and_switching_a_stat_card_keeps_the_row_and_card_in_view() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.stat_hub_available = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var lower_metric := "club.style_press"
	assert_true(await _tap_metric("club.capacity"), "the capacity stat did not open")
	var found := _cell_for(wiki.body.rows(), lower_metric)
	assert_false(found.is_empty(), "the lower stat vanished after opening the upper card")
	wiki.body.scroll_to(clampf(_cell_rect(found).position.y - 10.0, 0.0,
		wiki.body.max_scroll()))
	await get_tree().process_frame
	found = _cell_for(wiki.body.rows(), lower_metric)
	assert_false(found.is_empty(), "the lower stat vanished after scrolling")
	assert_true(wiki.tap(_tap_cell_point(found)), "the lower stat did not answer a tap")
	assert_eq(str(wiki.state.stat_expanded.get("metric", "")), lower_metric,
		"the lower stat did not take over the card")
	var after := _cell_for(wiki.body.rows(), lower_metric)
	assert_false(after.is_empty(), "the lower stat left the layout")
	var rect := _cell_rect(after)
	var top: float = wiki.body.scroll
	var bottom: float = top + wiki.body.size.y
	assert_gte(rect.position.y, top - 0.5,
		"switching cards left the tapped row above the viewport")
	assert_lte(rect.end.y, bottom + 0.5,
		"switching cards left the tapped row below the viewport")
	var card: Dictionary = {}
	for raw in wiki.body.rows():
		if str((raw as Dictionary).get("k", "")) == "statcard":
			card = raw
	assert_false(card.is_empty(), "the switched card is not laid out")
	assert_gte((card["rect"] as Rect2).position.y, top - 0.5,
		"the opened card sits above the viewport")
	assert_lte((card["rect"] as Rect2).end.y, bottom + 0.5,
		"the opened card sits below the viewport")
	var scope_doors := 0
	for raw in wiki.body.rows():
		var row: Dictionary = raw
		if not str(row.get("id", "")).begins_with("statscope:club.style_press:"):
			continue
		scope_doors += 1
		assert_lte((row["rect"] as Rect2).end.y, bottom + 0.5,
			"the scope chips sat below the viewport")
	assert_gt(scope_doors, 0, "the opened card drew no scope chips")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	found = _cell_for(wiki.body.rows(), lower_metric)
	assert_false(found.is_empty(), "the low stat fixture vanished")
	wiki.body.scroll_to(clampf(_cell_rect(found).end.y - wiki.body.size.y + 2.0, 0.0,
		wiki.body.max_scroll()))
	await get_tree().process_frame
	found = _cell_for(wiki.body.rows(), lower_metric)
	assert_true(wiki.tap(_tap_cell_point(found)), "the bottom-edge stat did not answer a tap")
	card = {}
	for raw in wiki.body.rows():
		if str((raw as Dictionary).get("k", "")) == "statcard":
			card = raw
	assert_false(card.is_empty(), "the bottom-edge stat laid out no card")
	assert_lte((card["rect"] as Rect2).end.y,
		wiki.body.scroll + wiki.body.size.y + 0.5,
		"tapping near the bottom opened the card below the viewport")
	wiki.open(WikiModel.LEAGUE, "")


func test_fit_view_scrolls_a_card_that_sits_outside_the_viewport() -> void:
	var body := _FitBody.new()
	body.size = Vector2(300.0, 400.0)
	body.rows_data = [
		{"k": "statcard", "metric": "club.capacity", "rect": Rect2(0.0, 600.0, 300.0, 120.0)},
	]
	var screen := _FitScreen.new()
	screen.body = body
	WikiStatBlock.fit_view(screen, "club.capacity")
	assert_almost_eq(body.scroll, 328.0, 0.01,
		"a card below the viewport was not scrolled fully into view")
	var tall := _FitBody.new()
	tall.size = Vector2(300.0, 400.0)
	tall.rows_data = [
		{"k": "statcard", "metric": "club.capacity", "rect": Rect2(0.0, 600.0, 300.0, 500.0)},
	]
	screen.body = tall
	WikiStatBlock.fit_view(screen, "club.capacity")
	assert_almost_eq(tall.scroll, 592.0, 0.01,
		"an oversized card was not aligned to the top margin")


func test_escape_collapses_the_bar_drawer_before_stepping_back() -> void:
	wiki.open(WikiModel.LEAGUE, "")
	wiki.push(WikiModel.TEAM, "ENG-MUN1")
	wiki.click("bar:toggle:club:style_press")
	assert_eq(str(wiki.state.open_bar), "club:style_press", "the drawer did not open")
	wiki.key(KEY_ESCAPE)
	assert_eq(str(wiki.state.open_bar), "", "escape did not collapse the drawer")
	assert_eq(wiki.stack.size(), 2, "escape stepped back while a drawer was open")
	assert_eq(_drawer_rows().size(), 0, "the drawer stayed laid out after escape")
	wiki.key(KEY_ESCAPE)
	assert_eq(wiki.stack.size(), 1, "a second escape did not step back")
	assert_eq(str(wiki.current()["page"]), "league",
		"the second escape landed on another page")
	wiki.open(WikiModel.MANAGER, "ENG-MUN1")
	wiki.click("bar:toggle:manager:patience")
	assert_eq(str(wiki.state.open_bar), "manager:patience",
		"the manager bar did not open")
	wiki.key(KEY_BACKSPACE)
	assert_eq(str(wiki.state.open_bar), "", "backspace did not collapse the manager drawer")
	assert_eq(str(wiki.current()["page"]), "manager",
		"backspace closed the manager page instead of its drawer")
	wiki.open(WikiModel.LEAGUE, "")


func test_switching_tabs_and_pages_collapses_the_drawer() -> void:
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	if WikiTabs.desktop(wiki.design_vp()):
		wiki.click("bar:toggle:club:style_press")
		assert_eq(str(wiki.state.open_bar), "club:style_press",
			"the drawer did not open")
		wiki.click("tab:SQUAD")
		assert_eq(str(wiki.state.open_bar), "", "a tab switch kept the drawer open")
		assert_eq(_drawer_rows().size(), 0, "a tab switch left a drawer laid out")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	wiki.click("bar:toggle:club:style_press")
	wiki.push(WikiModel.MANAGER, "ENG-MUN1")
	assert_eq(str(wiki.state.open_bar), "", "a page push kept the drawer open")
	assert_eq(_drawer_rows().size(), 0, "a page push left a drawer laid out")
	wiki.open(WikiModel.LEAGUE, "")


func _bottom_edge_bar(screen: WikiScreen) -> Dictionary:
	for raw in screen.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) != "bar" or str(row.get("slot_key", "")) == "":
			continue
		var rect: Rect2 = row["rect"]
		if rect.end.y > screen.body.size.y and rect.end.y <= screen.body.content_height():
			return row
	return {}


func _assert_bottom_edge_bar_nudges(screen: WikiScreen) -> void:
	screen.open(WikiModel.TEAM, "ENG-MUN1")
	var bar := _bottom_edge_bar(screen)
	assert_false(bar.is_empty(),
		"no club bar reaches the viewport bottom on %s" % screen.design_vp())
	if bar.is_empty():
		return
	var slot := str(bar["slot_key"])
	var rect: Rect2 = bar["rect"]
	screen.body.scroll_to(rect.end.y - screen.body.size.y)
	var before: float = screen.body.scroll
	assert_almost_eq(rect.end.y, before + screen.body.size.y, 0.5,
		"the bar did not sit on the viewport bottom edge")
	screen.click("bar:toggle:%s" % slot)
	var drawer := _drawer_for(slot, screen)
	assert_false(drawer.is_empty(), "the bottom-edge bar laid out no drawer")
	if drawer.is_empty():
		return
	assert_gt(screen.body.scroll, before,
		"a bottom-edge bar's drawer left the scroll unmoved")
	assert_lte((drawer["rect"] as Rect2).end.y,
		screen.body.scroll + screen.body.size.y + 0.5,
		"the nudge left the bottom-edge drawer below the viewport")


func test_opening_a_drawer_below_the_viewport_nudges_scroll_just_enough() -> void:
	for test in [[Vector2(1280.0, 720.0), false], [Vector2(913.0, 411.0), true]]:
		var holder := _painted_screen(test[0], test[1])
		_assert_bottom_edge_bar_nudges(holder["screen"])
		_drop_painted(holder)
	wiki.open(WikiModel.LEAGUE, "")

func _cell_for(rows: Array, metric: String) -> Dictionary:
	for ri in range(rows.size()):
		var row: Dictionary = rows[ri]
		for raw in row.get("stat_cells", []):
			var cell: Dictionary = raw
			var stat: Dictionary = cell.get("stat", {})
			if str(stat.get("metric", "")) == metric:
				return {"index": ri, "row": row, "cell": cell}
	return {}


func _door_id(prefix: String) -> String:
	for raw in wiki.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) != "door":
			continue
		var found := str(row.get("id", ""))
		if found.begins_with(prefix):
			return found
	return ""


func _tap_metric(metric: String) -> bool:
	var found := _cell_for(wiki.body.rows(), metric)
	if found.is_empty():
		return false
	var row: Dictionary = found["row"]
	wiki.body.scroll_to(clampf((row["rect"] as Rect2).position.y - 40.0, 0.0,
		wiki.body.max_scroll()))
	await get_tree().process_frame
	found = _cell_for(wiki.body.rows(), metric)
	if found.is_empty():
		return false
	row = found["row"]
	var cell: Dictionary = found["cell"]
	var local: Rect2 = cell["rect"]
	var content := (row["rect"] as Rect2).position + local.position + local.size * 0.5
	var p: Vector2 = wiki.body.position + content - Vector2(0.0, wiki.body.scroll)
	return wiki.tap(p)


func test_the_catalog_covers_every_metric_with_copy_and_routing() -> void:
	var ids := StatMetrics.all_ids()
	assert_eq(ids.size(), 103, "the metric catalogue lost a metric")
	var units := ["money", "count", "coefficient", "grade", "attribute", "axis", "rating", "rank"]
	var formats := ["money", "int", "decimal2", "decimal1", "grade", "percent", "axis", "rank"]
	for raw in ids:
		var metric := str(raw)
		var found := StatMetricCatalog.entry(metric)
		assert_false(found.is_empty(), "%s has no catalogue entry" % metric)
		assert_eq(str(found.get("label", "")), StatMetrics.label(metric),
			"%s label drifted from the metric table" % metric)
		for field in ["meaning", "drives", "unit", "format", "short", "family_label",
				"hub_tab", "hub_family", "hub_label", "default_scope", "direction"]:
			assert_true(str(found.get(field, "")) != "",
				"%s has no %s" % [metric, field])
		assert_true(units.has(str(found.get("unit", ""))), "%s unit is unknown" % metric)
		assert_true(formats.has(str(found.get("format", ""))), "%s format is unknown" % metric)
		var kind := str(found.get("kind", ""))
		assert_eq(str(found.get("hub_tab", "")),
			"clubs" if kind == StatMetrics.CLUB else "players",
			"%s hub tab drifted" % metric)
	assert_eq(StatMetricCatalog.all_for(StatMetrics.CLUB).size(), 38,
		"the club catalogue lost an entry")
	assert_eq(StatMetricCatalog.all_for(StatMetrics.PLAYER).size(), 65,
		"the player catalogue lost an entry")


func test_the_catalog_copy_and_formatting_match_the_accepted_design() -> void:
	var meanings := {
		"club.cash": "Money the club has in the bank right now.",
		"club.wage_bill": "The total weekly wages of every active player contract, shown for a whole season.",
		"club.ffp_headroom": "How much room the club has before it breaks the financial fair-play loss limit over the measured seasons.",
		"club.reputation": "How well the club is regarded in the world.",
		"club.capacity": "How many spectators the club's stadium can hold.",
		"club.uefa_five_year": "The club's UEFA coefficient total over the last five completed European seasons.",
		"club.uefa_seeding": "The coefficient UEFA actually seeds the club with: the higher of its five-season total and 20% of its association's five-season total.",
		"club.uefa_association": "The five-season UEFA coefficient of the club's national association.",
		"club.conmebol_rank": "The club's place in the frozen 2026 CONMEBOL club ranking.",
		"club.afc_rank": "The club's place in the AFC club order used for Asian competition seeding.",
		"club.style_possession": "How much the side tries to keep the ball.",
		"club.academy_facilities": "Training ground quality.",
		"player.overall": "The player's current overall rating.",
		"player.pac": "How quickly the player accelerates and runs.",
		"player.market_value": "What the market would pay for the player now.",
		"player.wage": "What the club pays him each week.",
		"player.wage_ask": "The weekly wage he would ask for on a new deal.",
		"player.form": "His recent match rating average over the last matches.",
		"player.season_goals": "Goals scored in the open season.",
	}
	for metric in meanings.keys():
		assert_eq(str(StatMetricCatalog.entry(str(metric)).get("meaning", "")),
			str(meanings[metric]), "%s meaning drifted" % str(metric))
	var ricardo := StatMetricCatalog.entry("player.crossing")
	assert_eq(str(ricardo.get("label", "")), "CROSSING", "a detailed attribute lost its name")
	assert_eq(str(ricardo.get("meaning", "")), "How strong the player is at crossing.",
		"a detailed attribute lost its standard copy")
	assert_eq(str(ricardo.get("drives", "")),
		"It feeds his match performance and market value.", "a detailed attribute lost its drive")
	assert_eq(str(StatMetricCatalog.entry("club.academy_facilities").get("drives", "")),
		"Together with coaching it lifts youth starting ratings and potential, speeds up player growth, and slows decline.",
		"facilities drive lost its academy lift")
	assert_eq(str(StatMetricCatalog.entry("club.academy_coaching").get("drives", "")),
		"Together with facilities it lifts youth starting ratings and potential, speeds up player growth, and slows decline.",
		"coaching drive lost its academy lift")
	assert_eq(StatMetricCatalog.format("club.cash", 125000000),
		MarketCurrency.format(125000000), "money did not format through the currency helper")
	assert_eq(StatMetricCatalog.format("club.uefa_five_year", 20.5), "20.50",
		"a coefficient did not format to two decimals")
	assert_eq(StatMetricCatalog.format("club.academy_facilities", 4), "4 / 5 · GOOD",
		"an academy grade did not format as n / 5 · WORD")
	assert_eq(StatMetricCatalog.format("club.conmebol_rank", 12), "#12",
		"a rank metric lost its hash")
	assert_eq(StatMetricCatalog.format("club.style_possession", 0.57), "57",
		"a tactical axis did not format as a percentage")
	assert_eq(StatMetricCatalog.format("player.form", 7.24), "7.2",
		"a form rating lost one decimal")
	assert_eq(StatMetricCatalog.format("player.overall", 91.0), "91",
		"an attribute is not an integer string")
	assert_eq(StatMetricCatalog.cue("club.cash", 94), "P94", "a percentile cue drifted")
	assert_eq(StatMetricCatalog.cue("club.cash", -1), "—",
		"a one-club cohort did not draw a dash")
	assert_eq(StatMetricCatalog.scope_label("club.capacity", "league", "PL"),
		"PREMIER LEAGUE", "the scope label did not name the league")


func test_club_pages_attach_cues_and_stat_cells() -> void:
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var built := WikiBodyLayout.build(page["blocks"], 1112.0, false, false)
	var capacity := _cell_for(built["rows"], "club.capacity")
	assert_false(capacity.is_empty(), "the club capacity stat was not attached")
	var point: Vector2 = (capacity["row"]["rect"] as Rect2).position \
		+ (capacity["cell"]["rect"] as Rect2).position + Vector2(4.0, 4.0)
	var hit := WikiStatBlock.stat_at(built["rows"], point)
	assert_eq(str(hit.get("metric", "")), "club.capacity", "stat_at missed the capacity cell")
	assert_eq(str(hit.get("kind", "")), "club", "stat_at lost the entity kind")
	assert_eq(str(hit.get("id", "")), "ENG-MUN1", "stat_at lost the entity id")
	var press := _cell_for(built["rows"], "club.style_press")
	assert_false(press.is_empty(), "the tactical press bar lost its stat")
	var bar_row: Dictionary = press["row"]
	assert_true(str(bar_row.get("k", "")) == "bar", "the tactical stat was not a bar row")
	assert_true(str((bar_row.get("meta", {}) as Dictionary).get("cue", "")) != "",
		"the tactical bar did not build its cue")
	var summary_metrics: Array = []
	for raw in page["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "kv" and bool(block.get("card", false)):
			for item in block["items"]:
				var stat := WikiStatCues.kv_stat(item)
				if not stat.is_empty():
					summary_metrics.append(str(stat.get("metric", "")))
	assert_in("club.season_position", summary_metrics, "the summary lost position")
	assert_in("club.capacity", summary_metrics, "the summary lost capacity")


func test_player_pages_attach_cues_to_bars_value_and_full_grid() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var simple := WikiModel.page(WikiModel.PLAYER, player_id, "SIMPLIFIED")
	var bars: Dictionary = {}
	var grid: Dictionary = {}
	for raw in simple["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "bars":
			bars = block
		elif str(block.get("k", "")) == "grid":
			grid = block
	assert_false(bars.is_empty(), "the simplified player page lost its bars")
	var first_bar: Array = (bars["items"] as Array)[0]
	var meta: Dictionary = first_bar[2]
	assert_eq(str((meta.get("stat", {}) as Dictionary).get("metric", "")), "player.pac",
		"the pace bar lost its metric")
	var built := WikiBodyLayout.build([bars], 800.0, false, false)
	var bar_row: Dictionary = built["rows"][0]
	assert_true(str(((bar_row.get("meta", {}) as Dictionary).get("cue", ""))).begins_with("P"),
		"the pace bar did not paint a percentile cue")
	assert_false((bar_row.get("stat_cells", []) as Array).is_empty(),
		"the pace bar lost its stat tap cell")
	var deals := WikiPlayerDeals.value_blocks(WikiModel.repo().player(player_id), player_id)
	var value_kv := {}
	for raw in deals:
		if str((raw as Dictionary).get("k", "")) == "kv":
			value_kv = raw
	var value_items: Array = value_kv.get("items", [])
	assert_eq(str(WikiStatCues.kv_stat(value_items[0]).get("metric", "")),
		"player.market_value", "the VALUE row lost its metric")
	assert_eq(str(WikiStatCues.kv_stat(value_items[1]).get("metric", "")),
		"player.wage_ask", "the WAGE ASK row lost its metric")
	var full := WikiModel.page(WikiModel.PLAYER, player_id, "FULL")
	var full_grid: Dictionary = {}
	for raw in full["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "grid":
			full_grid = block
	assert_false(full_grid.is_empty(), "the FULL player page lost its grid")
	var full_built := WikiBodyLayout.build([full_grid], 1112.0, false, false)
	var cross := _cell_for(full_built["rows"], "player.crossing")
	assert_false(cross.is_empty(), "a FULL attribute cell lost its cue")
	var cross_row: Dictionary = cross["row"]
	var first_meta: Dictionary = ((cross_row["groups"] as Array)[0]["cells"][0] as Array)[3]
	assert_true(str(first_meta.get("cue", "")).begins_with("P"),
		"the FULL grid did not build a percentile cue")


func test_kv_cues_sit_beside_values_and_drop_to_their_own_line_when_narrow() -> void:
	var stat := WikiStatCues.stat_for("club.capacity", "ENG-MUN1")
	assert_false(stat.is_empty(), "the capacity stat fixture is unavailable")
	var block := {"k": "kv", "items": [["CAPACITY", "60,704", false, "", stat]]}
	var wide := WikiBodyLayout.build([block], 400.0, false, false)
	var wide_row: Dictionary = wide["rows"][0]
	assert_almost_eq((wide_row["rect"] as Rect2).size.y,
		WikiBodyLayout.kv_label_h() + WikiBodyLayout.kv_value_line()
		+ WikiBodyLayout.KV_BOTTOM, 0.01,
		"a wide kv cue changed the row height")
	var node := WikiRow.new()
	add_child(node)
	node.size = (wide_row["rect"] as Rect2).size
	node.show_row(wide_row, false)
	var key := node.get_node("Key0") as Label
	var val := node.get_node("Val0") as Label
	var cue := node.get_node_or_null("Cue0") as Label
	assert_not_null(cue, "a wide kv stat drew no cue")
	assert_eq(val.text, "60,704", "the kv value text drifted")
	assert_eq(key.text, "CAPACITY", "the kv key text drifted")
	assert_eq(cue.text, stat_text(stat, ""), "the kv cue text drifted")
	assert_eq(cue.get_theme_font_size("font_size"), 10, "the kv cue size drifted")
	assert_true(cue.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"dim")),
		"a closed kv cue is not dim")
	assert_lte(val.position.x + val.size.x, cue.position.x - 8.0 + 0.5,
		"the kv value ran into its cue")
	node.queue_free()
	var narrow := WikiBodyLayout.build([block], 100.0, false, false)
	var narrow_row: Dictionary = narrow["rows"][0]
	assert_almost_eq((narrow_row["rect"] as Rect2).size.y,
		WikiBodyLayout.kv_label_h() + WikiBodyLayout.kv_value_line()
		+ WikiBodyLayout.kv_desc_line() + WikiBodyLayout.KV_BOTTOM, 0.01,
		"a narrow kv cue did not add its measured line")
	var narrow_node := WikiRow.new()
	add_child(narrow_node)
	narrow_node.size = (narrow_row["rect"] as Rect2).size
	narrow_node.show_row(narrow_row, false)
	var narrow_val := narrow_node.get_node("Val0") as Label
	var narrow_cue := narrow_node.get_node_or_null("Cue0") as Label
	assert_not_null(narrow_cue, "a narrow kv stat drew no cue")
	assert_gt(narrow_cue.position.y, narrow_val.position.y, "the narrow cue stayed beside the value")
	narrow_node.queue_free()
	var opened := WikiBodyLayout.build([block], 400.0, false, false, "", "club.capacity")
	var open_node := WikiRow.new()
	add_child(open_node)
	open_node.size = Vector2(400.0, 48.0)
	open_node.show_row(opened["rows"][0], false)
	var open_cue := open_node.get_node("Cue0") as Label
	assert_true(open_cue.text.ends_with("▲"), "an open stat cue lost its up mark")
	assert_true(open_cue.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"gold")),
		"an open stat cue is not gold")
	open_node.queue_free()
	assert_eq(WikiStatCues.cue_text({"metric": "club.capacity", "percentile": -1}, ""),
		"—", "a one-club cohort did not draw a dash")


func stat_text(stat: Dictionary, open_metric: String) -> String:
	return WikiStatCues.cue_text(stat, open_metric)


func test_tapping_a_stat_opens_one_card_and_switching_scope_updates_it() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.stat_hub_available = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_metric("club.capacity"), "the capacity stat did not answer a tap")
	assert_eq(str(wiki.state.stat_expanded.get("metric", "")), "club.capacity",
		"the tapped stat was not remembered")
	var cards := 0
	var card: Dictionary = {}
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "statcard":
			cards += 1
			card = row
	assert_eq(cards, 1, "tapping a stat did not insert exactly one card")
	assert_eq(str(card.get("label", "")), "CAPACITY", "the card header lost its label")
	assert_true(str(card.get("meaning", "")).contains("How many spectators"),
		"the card lost its meaning copy")
	assert_true(str(card.get("compare", "")).contains("RANK #"),
		"the card lost its rank line")
	assert_true(str(card.get("distribution", "")).contains("MEDIAN"),
		"the card lost its median and average line")
	var rendered := WikiRow.new()
	add_child(rendered)
	rendered.size = (card["rect"] as Rect2).size
	rendered.show_row(card, false)
	assert_not_null(rendered.get_node_or_null("Meaning"), "the card painted no meaning")
	assert_not_null(rendered.get_node_or_null("Compare"), "the card painted no comparison")
	assert_not_null(rendered.get_node_or_null("Distribution"), "the card painted no distribution")
	rendered.queue_free()
	assert_eq(_door_id("stathub:"), "", "a leaderboard door appeared without the hub")
	var scope_door := _door_id("statscope:club.capacity:country")
	assert_true(scope_door != "", "the card lost its country scope chip")
	var before: float = wiki.body.scroll
	wiki.click(scope_door)
	assert_eq(str(wiki.state.stat_expanded.get("scope", "")), "country",
		"the scope chip did not switch the card scope")
	assert_true(str(wiki.state.stat_expanded.get("metric", "")) == "club.capacity",
		"the scope chip changed the stat")
	var after_card: Dictionary = {}
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "statcard":
			after_card = row
	assert_true(str(after_card.get("compare", "")).contains("ENGLAND"),
		"the scope switch did not read the country cohort")
	assert_almost_eq(wiki.body.scroll, before, 0.5, "switching scope moved the scroll")
	assert_true(await _tap_metric("club.capacity"), "the same stat did not answer the second tap")
	assert_true(wiki.state.stat_expanded.is_empty(), "a second tap did not close the card")
	for row in wiki.body.rows():
		assert_ne(str((row as Dictionary).get("k", "")), "statcard",
			"the closed card stayed laid out")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_metric("club.season_points"), "another stat did not open")
	var point: Dictionary = _cell_for(wiki.body.rows(), "club.season_points")
	assert_false(point.is_empty(), "the second stat cell vanished")
	wiki.open(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	await get_tree().process_frame
	assert_true(wiki.state.stat_expanded.is_empty(), "a page change kept the open card")


func test_view_leaderboard_shows_only_with_the_hub_and_emits_the_request() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.stat_hub_available = false
	wiki.open(WikiModel.PLAYER, player_id)
	await get_tree().process_frame
	assert_true(await _tap_metric("player.overall"), "the overall stat did not answer a tap")
	assert_eq(_door_id("stathub:"), "", "the hub door showed when unavailable")
	assert_true(await _tap_metric("player.overall"), "the open stat did not close")
	wiki.stat_hub_available = true
	assert_true(await _tap_metric("player.overall"), "the stat did not reopen for the hub")
	var door := _door_id("stathub:")
	assert_true(door != "", "the reachable hub drew no VIEW LEADERBOARD door")
	assert_true(str(wiki.state.stat_expanded.get("scope", "")) == "position_league",
		"the player card did not default to the position league")
	var position := str(wiki.state.stat_expanded.get("position", ""))
	assert_true(position != "", "the player card lost its position family")
	var sent: Array = []
	wiki.stat_hub_requested.connect(func(metric: String, scope: String, pos: String) -> void:
		sent.append([metric, scope, pos]))
	wiki.click(door)
	assert_eq(sent.size(), 1, "VIEW LEADERBOARD did not emit exactly one request")
	assert_eq(str(sent[0][0]), "player.overall", "the request lost its metric")
	assert_eq(str(sent[0][1]), "position_league", "the request lost its scope")
	assert_eq(str(sent[0][2]), position, "the request lost its position")
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.stat_hub_available = false
	wiki.open(WikiModel.LEAGUE, "")


func test_touch_cue_cells_meet_the_finger_floor() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var simple := WikiModel.page(WikiModel.PLAYER, player_id, "SIMPLIFIED")
	var bars: Dictionary = {}
	for raw in simple["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "bars":
			bars = block
	var built := WikiBodyLayout.build([bars], 360.0, false, true)
	for raw in built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "bar":
			continue
		for raw_cell in row.get("stat_cells", []):
			var rect: Rect2 = (raw_cell as Dictionary)["rect"]
			assert_gte(rect.size.y, 44.0, "a touch bar cell is under a finger")
	var full := WikiModel.page(WikiModel.PLAYER, player_id, "FULL")
	var grid: Dictionary = {}
	for raw in full["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "grid":
			grid = block
	var grid_built := WikiBodyLayout.build([grid], 360.0, false, true)
	var cells := 0
	for raw in grid_built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "gridrow":
			continue
		for raw_cell in row.get("stat_cells", []):
			var rect: Rect2 = (raw_cell as Dictionary)["rect"]
			assert_gte(rect.size.y, 44.0, "a touch grid cell is under a finger")
			cells += 1
	assert_gt(cells, 10, "the touch grid laid out no stat cells")


func test_a_data_refresh_keeps_the_card_and_a_tab_change_clears_it() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.stat_hub_available = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_metric("club.capacity"), "the capacity stat did not open")
	wiki.state.changed.emit("data")
	await get_tree().process_frame
	assert_eq(str(wiki.state.stat_expanded.get("metric", "")), "club.capacity",
		"a data refresh dropped the open stat")
	var cards := 0
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "statcard":
			cards += 1
	assert_eq(cards, 1, "a data refresh dropped or duplicated the card")
	if wiki.sync.set_tab("SQUAD"):
		assert_true(wiki.state.stat_expanded.is_empty(),
			"a tab change kept the open stat card")
	wiki.open(WikiModel.LEAGUE, "")


func test_the_public_refresh_rebuilds_the_open_page() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var title := str(wiki.page_data.get("title", ""))
	wiki.page_data = {}
	wiki.refresh()
	await get_tree().process_frame
	assert_eq(str(wiki.page_data.get("title", "")), title,
		"the public refresh did not rebuild the open page")
	wiki.open(WikiModel.LEAGUE, "")


func test_ranking_sections_stay_hidden_without_an_active_continental_save() -> void:
	assert_eq(WikiTabs.section_tab("team", "CONMEBOL RANKING", "SQUAD"), "OVERVIEW",
		"CONMEBOL RANKING is not mapped to OVERVIEW")
	assert_eq(WikiTabs.section_tab("team", "AFC ORDER", "SQUAD"), "OVERVIEW",
		"AFC ORDER is not mapped to OVERVIEW")
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	for raw in page["blocks"]:
		var text := str((raw as Dictionary).get("text", ""))
		assert_false(text == "CONMEBOL RANKING" or text == "AFC ORDER",
			"a snapshot club page drew a continental ranking section")


func test_wiki_header_paint_owns_the_header_chrome() -> void:
	var header := FileAccess.get_file_as_string("res://scripts/ui/wiki_header.gd")
	assert_false(header.is_empty(), "the wiki header did not load")
	for helper in ["func paint(", "static func _title_block(", "static func _subtitle(",
			"static func _crumbs(", "static func _cover_band(", "static func _add_bar_hint(",
			"static func _reading(", "static func _furniture("]:
		assert_eq(header.find(helper), -1, "WikiHeader still owns %s" % helper)
	var paint := FileAccess.get_file_as_string("res://scripts/ui/wiki_header_paint.gd")
	assert_false(paint.is_empty(), "the wiki header paint owner did not load")
	assert_true(paint.contains("static func paint("), "WikiHeaderPaint lost the header paint")
	assert_true(paint.contains("static func furniture("),
		"WikiHeaderPaint lost the header furniture")
	assert_true(paint.contains("WikiHeader.metrics("),
		"WikiHeaderPaint did not read the header layout")


func test_wiki_header_paint_owner_renders_the_league_header() -> void:
	wiki.touch = false
	wiki.open(WikiModel.LEAGUE, "")
	await get_tree().process_frame
	var view: WikiChromeView = wiki.chrome
	WikiHeaderPaint.paint(wiki)
	var saw_back := false
	for b in wiki.buttons:
		if str(b["id"]) == "back":
			saw_back = true
	assert_gt(view._labels.size(), 0, "the header paint owner drew no labels")
	assert_true(saw_back, "the header paint owner registered no back door")


func _widen() -> void:
	wiki.ui_scale = 1.0
	wiki.touch = false


func _example_titles(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary).get("title", "")))
	return out


func test_the_dialog_layout_is_two_by_two_on_desktop() -> void:
	var wide := DevExamplesSheet.build_layout(Vector2(1600.0, 906.0), false)
	assert_false(bool(wide["compact"]), "a desktop viewport read compact")
	assert_eq(int(wide["cols"]), 2, "the desktop grid is not two columns")
	var panel: Rect2 = wide["panel"]
	assert_almost_eq(panel.size.x, 840.0, 0.01, "the desktop sheet width drifted")
	assert_lte(panel.size.y, 906.0 - 48.0, "the desktop sheet ran past the viewport")
	assert_almost_eq(panel.get_center().x, 800.0, 0.01, "the desktop sheet is not centred")
	assert_gte((wide["close"] as Rect2).size.x, 34.0,
		"the desktop close button is under the minimum target")
	var cards: Array = wide["cards"]
	assert_eq(cards.size(), 4, "the dialog lost an example card")
	var xs := {}
	var ys := {}
	for raw in cards:
		var rect: Rect2 = raw
		xs[snappedf(rect.position.x, 0.01)] = true
		ys[snappedf(rect.position.y, 0.01)] = true
		assert_almost_eq(rect.size.x, float(wide["card_w"]), 0.01,
			"a card left its column width")
		assert_almost_eq(rect.size.y, float(wide["card_h"]), 0.01, "a card left its row height")
	assert_eq(xs.size(), 2, "the desktop cards are not two columns")
	assert_eq(ys.size(), 2, "the desktop cards are not two rows")
	assert_almost_eq(float(wide["max_scroll"]), 0.0, 0.01, "the desktop grid overflowed")
	var tablet := DevExamplesSheet.build_layout(Vector2(900.0, 700.0), false)
	assert_eq(int(tablet["cols"]), 2, "a tablet viewport dropped the 2x2 grid")
	assert_almost_eq((tablet["panel"] as Rect2).size.x, 840.0, 0.01,
		"the tablet sheet width drifted")


func test_the_dialog_layout_stacks_four_cards_on_phones() -> void:
	var phone := DevExamplesSheet.build_layout(Vector2(411.0, 914.0), true)
	assert_true(bool(phone["compact"]), "a phone viewport read wide")
	assert_eq(int(phone["cols"]), 1, "the phone grid is not one column")
	var panel: Rect2 = phone["panel"]
	assert_almost_eq(panel.size.x, 411.0 - 24.0, 0.01, "the phone sheet width drifted")
	assert_lte(panel.size.y, 914.0 - 32.0, "the phone sheet ran past the viewport")
	var close_rect: Rect2 = phone["close"]
	assert_gte(close_rect.size.x, UiChrome.TAP_H, "the phone close button is under a finger")
	assert_gte(close_rect.size.y, UiChrome.TAP_H, "the phone close button is under a finger")
	var xs := {}
	var ys := {}
	for raw in phone["cards"]:
		var rect: Rect2 = raw
		xs[snappedf(rect.position.x, 0.01)] = true
		ys[snappedf(rect.position.y, 0.01)] = true
	assert_eq(xs.size(), 1, "the phone cards kept a grid column")
	assert_eq(ys.size(), 4, "the phone cards did not stack one per row")
	var short := DevExamplesSheet.build_layout(Vector2(914.0, 411.0), true)
	assert_true(bool(short["compact"]), "a landscape phone viewport read wide")
	assert_eq(int(short["cols"]), 1, "a landscape phone lost its single column")
	assert_gt(float(short["max_scroll"]), 0.0, "a short phone body did not overflow")
	assert_lte((short["panel"] as Rect2).size.y, 411.0 - 32.0,
		"the short phone sheet ran past the viewport")


func test_the_legend_shares_four_items_and_never_names_potential() -> void:
	var wide := DevExamplesSheet.legend_plan(808.0)
	var wide_labels: Array = []
	var wide_rows: Array = wide["rows"]
	for raw in wide_rows:
		for item in raw:
			wide_labels.append(str((item as Dictionary)["label"]))
	assert_eq(wide_labels, ["HISTORY", "PROJECTION", "NOW", "PEAK"],
		"the shared legend drifted")
	assert_eq(wide_rows.size(), 1, "a wide legend wrapped needlessly")
	assert_eq(float(wide["height"]), DevExamplesLayout.LEGEND_ROW_H,
		"the wide legend height drifted")
	var narrow := DevExamplesSheet.legend_plan(339.0)
	var rows: Array = narrow["rows"]
	assert_eq(rows.size(), 2, "a narrow legend did not wrap into two rows")
	assert_eq(str(((rows[0] as Array)[0] as Dictionary)["label"]), "HISTORY",
		"the first legend row drifted")
	assert_eq(str(((rows[0] as Array)[1] as Dictionary)["label"]), "PROJECTION",
		"the first legend row drifted")
	assert_eq(str(((rows[1] as Array)[0] as Dictionary)["label"]), "NOW",
		"the second legend row drifted")
	assert_eq(str(((rows[1] as Array)[1] as Dictionary)["label"]), "PEAK",
		"the second legend row drifted")
	assert_almost_eq(float(narrow["height"]), DevExamplesLayout.LEGEND_ROW_H * 2.0, 0.01,
		"the narrow legend height drifted")
	for raw in rows:
		for item in raw:
			var label := str((item as Dictionary)["label"])
			assert_false(label.contains("POT"), "the legend names a potential ceiling")


func test_the_dialog_reuses_the_four_cached_archetype_curves() -> void:
	var rows := DevExamplesSheet.curve_rows("#ffcc44")
	assert_eq(rows.size(), 4, "the dialog lost an archetype curve")
	assert_eq(_example_titles(rows), ["WONDERKID · EARLY RISE", "AVERAGE STARTER · PRIME",
		"LATE BLOOMER · LATE PEAK", "DECLINING VETERAN · PAST PEAK"],
		"the four example cards drifted")
	for raw in rows:
		var row: Dictionary = raw
		assert_eq(str(row.get("k", "")), "curve", "an example card is not a curve")
		assert_true(bool(row.get("mini", false)), "an example card dropped the mini renderer")
		assert_eq(str(row.get("label", "x")), "", "an example card painted a potential label")
		assert_eq(str(row.get("accent", "")), "#ffcc44", "an example card ignored the page accent")


func test_the_sheet_opens_from_the_door_and_dismisses_every_way() -> void:
	_widen()
	wiki.open(WikiModel.TEAM, DEV_EXAMPLES_CLUB)
	await get_tree().process_frame
	assert_false(wiki.dev_examples.is_open(), "the dialog opened on its own")
	var depth: int = wiki.stack.size()
	wiki.click("dev_examples:open")
	assert_true(wiki.dev_examples.is_open(), "the examples door did not open the dialog")
	assert_true(wiki.dev_examples.visible, "the dialog node stayed hidden")
	var panel: Rect2 = wiki.dev_examples.panel_rect()
	assert_true(panel.size.x > 0.0 and panel.size.y > 0.0, "the dialog laid out no panel")
	assert_true(Rect2(Vector2.ZERO, wiki.design_vp()).encloses(panel),
		"the dialog left the viewport")
	assert_eq(wiki.button_at(wiki.dev_examples.close_rect().get_center()), "dev_examples:close",
		"the close button did not answer")
	assert_eq(wiki.button_at(panel.get_center()), "", "a press inside the sheet named a door")
	assert_eq(wiki.button_at(Vector2(4.0, 4.0)), "dev_examples:outside",
		"a press on the scrim named no dismissal")
	wiki.click("dev_examples:close")
	assert_false(wiki.dev_examples.is_open(), "the close button left the dialog open")

	wiki.click("dev_examples:open")
	wiki.click("dev_examples:outside")
	assert_false(wiki.dev_examples.is_open(), "an outside press left the dialog open")

	wiki.click("dev_examples:open")
	assert_true(wiki.key(KEY_ESCAPE), "escape did not own the open dialog")
	assert_false(wiki.dev_examples.is_open(), "escape left the dialog open")
	assert_eq(wiki.stack.size(), depth, "escape walked the page back behind the dialog")
	wiki.click("dev_examples:open")
	assert_true(wiki.key(KEY_BACKSPACE), "backspace did not own the open dialog")
	assert_false(wiki.dev_examples.is_open(), "backspace left the dialog open")
	assert_eq(wiki.stack.size(), depth, "backspace walked the page back behind the dialog")
	assert_true(wiki.is_open(), "dismissing the dialog closed the encyclopedia")

	wiki.push(WikiModel.PLAYER, TestSquad.id_of(DEV_EXAMPLES_CLUB, "B. Fernandes"))
	await get_tree().process_frame
	wiki.click("dev_examples:open")
	assert_true(wiki.dev_examples.is_open(), "the player examples door did not open the dialog")
	wiki.sync.set_tab("PROFILE")
	assert_false(wiki.dev_examples.is_open(), "a desktop tab switch left the dialog open")
	wiki.click("dev_examples:open")
	wiki.push(WikiModel.TEAM, DEV_EXAMPLES_CLUB)
	await get_tree().process_frame
	assert_false(wiki.dev_examples.is_open(), "a page switch left the dialog open")
	wiki.click("dev_examples:open")
	wiki.close()
	assert_false(wiki.dev_examples.is_open(), "closing the encyclopedia left the dialog open")
	wiki.open(WikiModel.LEAGUE, "")


func test_opening_the_dialog_dismisses_open_overlays() -> void:
	_widen()
	wiki.open(WikiModel.TEAM, DEV_EXAMPLES_CLUB)
	await get_tree().process_frame
	wiki.click("jump:open")
	assert_true(wiki.jump.is_open(), "the sections band did not open its list")
	wiki.click("dev_examples:open")
	assert_true(wiki.dev_examples.is_open(), "the examples door did not open the dialog")
	assert_false(wiki.jump.is_open(), "the dialog left the section list open")
	wiki.click("dev_examples:close")


func test_the_dialog_scrolls_only_its_stacked_body_and_keeps_the_page() -> void:
	_widen()
	wiki.ui_scale = DEV_EXAMPLES_SCROLLER_VP
	wiki.touch = true
	wiki.open(WikiModel.TEAM, DEV_EXAMPLES_CLUB)
	await get_tree().process_frame
	await get_tree().process_frame
	var vp: Vector2 = wiki.design_vp()
	assert_true(vp.x < 720.0, "the scroll fixture did not reach a compact viewport")
	assert_true(wiki.body.max_scroll() > 40.0, "the club page cannot scroll to prove blocking")
	var travel: float = minf(80.0, wiki.body.max_scroll())
	wiki.body.scroll_to(travel)
	var tab_before := str(wiki.current().get("tab", ""))
	var page_scroll: float = wiki.body.scroll
	var rows_before: int = wiki.body.rows().size()
	wiki.click("dev_examples:open")
	await get_tree().process_frame
	assert_true(wiki.dev_examples.is_open(), "the examples door did not open the dialog")
	var panel: Rect2 = wiki.dev_examples.panel_rect()
	assert_lte(panel.end.x, vp.x, "the compact sheet ran past the viewport")
	assert_gte(panel.size.y, 100.0, "the compact sheet collapsed its body")
	assert_true(wiki.dev_examples.body_rect().size.y > 0.0,
		"the compact sheet laid out no scrolling body")
	var cards: Array = wiki.dev_examples.card_rects()
	assert_eq(cards.size(), 4, "the compact sheet lost a card")
	var xs := {}
	var ys := {}
	for raw in cards:
		var rect: Rect2 = raw
		xs[snappedf(rect.position.x, 0.01)] = true
		ys[snappedf(rect.position.y, 0.01)] = true
	assert_eq(xs.size(), 1, "the compact sheet kept two columns")
	assert_eq(ys.size(), 4, "the compact sheet did not stack four cards")
	assert_true(WikiScreenFlows.wheel_blocked(wiki), "the dialog did not block wheel scrolling")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_LEFT
	wheel.pressed = true
	assert_false(wiki.wheel(wheel), "a horizontal wheel scrolled behind the dialog")
	assert_false(wiki.tap(Vector2(40.0, 200.0)),
		"a background tap fired through the dialog")
	wiki.scroll_by(90.0, 60.0)
	assert_almost_eq(wiki.body.scroll, page_scroll, 0.01,
		"a drag scrolled the page behind the dialog")
	assert_gt(wiki.dev_examples.scroll_position(), 0.0, "the dialog body did not scroll")
	var moved: float = wiki.dev_examples.scroll_position()
	assert_true(wiki.key(KEY_DOWN), "the down key did not own the open dialog")
	assert_gt(wiki.dev_examples.scroll_position(), moved, "the down key did not scroll the dialog")
	assert_almost_eq(wiki.body.scroll, page_scroll, 0.01,
		"a scroll key moved the page behind the dialog")
	wiki.key(KEY_END)
	assert_true(wiki.dev_examples.scroll_position() > 0.0, "END did not reach the dialog bottom")
	var bottom: float = wiki.dev_examples.scroll_position()
	var top_shift: float = float(DevExamplesSheet.build_layout(vp, true)["max_scroll"])
	assert_almost_eq(bottom, top_shift, 0.01, "END did not reach the last card")
	wiki.key(KEY_HOME)
	assert_almost_eq(wiki.dev_examples.scroll_position(), 0.0, 0.01,
		"HOME did not return to the first card")
	wiki.click("dev_examples:outside")
	assert_false(wiki.dev_examples.is_open(), "an outside press left the dialog open")
	assert_almost_eq(wiki.body.scroll, page_scroll, 0.01,
		"closing the dialog moved the page scroll")
	assert_eq(str(wiki.current().get("tab", "")), tab_before,
		"closing the dialog changed the active tab")
	assert_eq(wiki.body.rows().size(), rows_before, "closing the dialog rebuilt the page rows")
	_widen()
	wiki.open(WikiModel.LEAGUE, "")


func test_player_value_block_notes_youth_potential_premium() -> void:
	var season = _picker_fresh("Wiki Value Note")
	assert_not_null(season, "the seeded season was not created: %s" % LeagueSaveErrors.last)
	if season == null:
		return
	var row := PLDatabase.row(
		"SELECT id, ovr FROM player WHERE age > 0 AND age <= 23 AND ovr >= 70 "
		+ "ORDER BY ovr DESC, id LIMIT 1;")
	var probe_id := str(row.get("id", ""))
	var ovr := int(row.get("ovr", 0))
	assert_true(probe_id != "", "the fixture has no young probe player")
	if probe_id == "":
		season.close()
		return
	PLDatabase.execute("INSERT OR REPLACE INTO player_development (player_id, potential, "
		+ "peak_age, curve_seed, base_ovr) VALUES (?, ?, 27.0, 1, ?);",
		[probe_id, mini(ovr + 20, 99), ovr])
	var probe := WikiModel.repo().player(probe_id)
	var contract := MarketContracts.of_player(probe_id)
	var day := str(LeagueSave.current.current_date())
	var pot := DevelopmentView.potential(probe_id, ovr)
	var breakdown := MarketValuation.breakdown(probe, contract, day, pot)
	var note := MarketRationaleCopy.player_value_note(breakdown)
	var deals := WikiPlayerDeals.value_blocks(probe, probe_id)
	var found := {}
	for raw in deals:
		if str((raw as Dictionary).get("k", "")) == "note":
			found = raw
	var built := WikiBodyLayout.build(deals, 400.0, false, false)
	var row_note := {}
	for raw in built["rows"]:
		if str((raw as Dictionary).get("k", "")) == "note":
			row_note = raw
	var plain_id := str(PLDatabase.row(
		"SELECT p.id FROM player p LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE p.id <> ? AND (d.potential IS NULL OR p.age > 23 OR d.potential - p.ovr < 3) "
		+ "LIMIT 1;", [probe_id]).get("id", ""))
	var plain_notes := 0
	if plain_id != "":
		for raw in WikiPlayerDeals.value_blocks(WikiModel.repo().player(plain_id), plain_id):
			if str((raw as Dictionary).get("k", "")) == "note":
				plain_notes += 1
	season.close()
	assert_true(bool(breakdown.get("has_potential_premium", false)),
		"the probe did not get a youth potential premium")
	assert_true(note != "", "a youth premium probe produced no note")
	assert_eq(str(found.get("text", "")), note,
		"the player VALUE section lost its youth premium note")
	assert_false(row_note.is_empty(), "the player VALUE note did not lay out")
	assert_true(plain_id != "", "the fixture has no non-premium player")
	assert_eq(plain_notes, 0, "a player without a youth premium got the value note")
