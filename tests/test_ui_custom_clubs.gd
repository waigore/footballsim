extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const DESK := Vector2(1600, 900)
const PHONES := [Vector2(913, 411), Vector2(411, 914)]

var folder := ""
var saves := ""
var shell: AppShell = null
var example: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	folder = TestScratch.new_dir("ui_custom_clubs")
	saves = TestScratch.new_dir("ui_custom_clubs_saves")
	CustomClubStore.dir = folder
	TestScratch.save_dir = saves
	shell = AppShell.new()
	shell.prefs_path = TestScratch.file("ui_custom_clubs.cfg")
	add_child(shell)
	shell.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shell.size = DESK


func after_all() -> void:
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.save_dir = ""
	TestScratch.release(folder)
	TestScratch.release(saves)
	if is_instance_valid(shell):
		shell.queue_free()


func before_each() -> void:
	TestScratch.clear(folder)
	TestScratch.clear(saves)
	shell.size = DESK
	shell.touch = false
	shell.state.confirm_action = "quit"
	shell.confirm.close()
	shell.nav.open_menu(false, false)


func _open() -> CustomClubsScreen:
	shell.clubs_flow.open()
	return shell.clubs


func _tap(id: String) -> void:
	var r := shell.clubs.rect_for(id)
	assert_gt(r.size.x, 0.0, "no door %s" % id)
	shell.click(r.get_center())


func _first(prefix: String) -> String:
	for id in shell.clubs.doors.keys():
		if str(id).begins_with(prefix):
			return str(id)
	return ""


func _save_with(name: String, clubs: Array) -> void:
	var db := SQLite.new()
	db.path = saves.path_join(name + ".sqlite")
	assert_true(db.open_db(), "scratch save did not open")
	db.query("CREATE TABLE save_meta (key TEXT PRIMARY KEY, value TEXT);")
	var rows := [["name", name], ["status", "in_progress"], ["custom_clubs", JSON.stringify(clubs)]]
	for row in rows:
		db.query_with_bindings("INSERT INTO save_meta (key, value) VALUES (?, ?);", row)
	db.close_db()


func test_the_menu_carries_a_custom_clubs_door_between_load_and_settings() -> void:
	var ids := MenuLayout.door_ids(false, false)
	assert_eq(ids.find("custom_clubs"), ids.find("load_league") + 1, "the door is not after Load League")
	assert_eq(ids.find("custom_competitions"), ids.find("custom_clubs") + 1, "competitions do not follow")
	assert_eq(str(MenuLayout.door_hints(false, false)["custom_clubs"]), "C", "the door has no C key")
	assert_eq(MenuLayout.door_label("custom_clubs"), "CUSTOM CLUBS", "the door label drifted")
	var door := shell.menu.rect_for("custom_clubs")
	shell.click(door.get_center())
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "the door did not open the list")
	assert_true(shell.key(KEY_ESCAPE), "Esc was not taken by the list")
	assert_eq(shell.screen, AppShell.SCREEN_MENU, "Esc did not go back to the menu")
	assert_true(shell.key(KEY_C), "C was not taken by the menu")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "C did not open the list")


func test_an_empty_list_invites_the_first_club_and_new_opens_a_valid_draft() -> void:
	var screen := _open()
	assert_true(screen.doors.has("new"), "the empty state has no create door")
	assert_true(screen.get_node("Body/EmptyLead") != null, "the empty state has no lead line")
	_tap("new")
	assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT, "NEW CLUB did not open the wizard")
	assert_true(bool(shell.wizard_flow.draft.check()["ok"]), "the new draft is not valid")
	assert_true(shell.wizard_flow.save(), "the default draft did not save")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "save did not return to the list")
	assert_true(screen._banner.visible, "the saved banner did not show")
	assert_true(screen.doors.has("edit:%s" % _first("del:").substr(4)), "a card has no EDIT door")
	assert_eq(screen.clubs[0]["name"], CustomClubDefaults.NAME, "the first default name drifted")
	assert_true(shell.key(KEY_N), "N was not taken by the list")
	assert_eq(str(shell.wizard_flow.draft.read("identity/name")), "%s 2" % CustomClubDefaults.NAME,
		"names collided")


func test_a_card_shows_stature_ovr_and_squad_count() -> void:
	CustomClubStore.write(example)
	var screen := _open()
	var row: Dictionary = screen.clubs[0]
	assert_eq(str(row["name"]), "Redwood Athletic", "the card lost the club name")
	assert_true(str(row["detail"]).contains(CustomClubStature.label("established")), "no stature label")
	assert_true(str(row["detail"]).contains("%d OVR" % CustomClubPlayers.average_ovr(example)), "no OVR")
	assert_true(str(row["detail"]).contains("24 players"), "no squad count")
	var crest := screen.get_node("Body").get_child(0).get_node("Crest") as CustomClubCrest
	assert_eq(crest.abbr, "RWA", "the crest lost the abbreviation")
	assert_eq(crest.pattern, "stripes", "the crest lost the pattern")


func test_duplicate_adds_a_copy_and_delete_asks_first() -> void:
	CustomClubStore.write(example)
	_open()
	_tap(_first("dup:"))
	assert_eq(CustomClubStore.list()["clubs"].size(), 2, "DUPLICATE did not add a copy")
	var target := _first("del:")
	_tap(target)
	assert_eq(shell.screen, AppShell.SCREEN_CONFIRM, "DELETE did not ask first")
	assert_eq(shell.confirm.body, CustomClubsFlow.delete_body([]), "an unused club warned about saves")
	shell.key(KEY_ESCAPE)
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "cancel did not return to the list")
	assert_eq(CustomClubStore.list()["clubs"].size(), 2, "cancel deleted the club")
	_tap(target)
	shell.confirm.press("confirm")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "confirm did not return to the list")
	assert_eq(CustomClubStore.list()["clubs"].size(), 1, "confirm did not delete the club")


func test_delete_names_the_saves_that_use_the_club() -> void:
	CustomClubStore.write(example)
	var id := str(example["id"])
	_save_with("Season One", [{"custom_club_id": id, "slot_id": "ENG-ARS1"}])
	_save_with("Other Save", [{"custom_club_id": "someone-else"}])
	assert_eq(LeagueSaveCatalog.referencing(id), ["Season One"], "the scan missed or over-matched")
	_open()
	_tap("del:" + id)
	assert_true(shell.confirm.body.contains("Season One"), "the warning did not name the save")
	assert_false(shell.confirm.body.contains("Other Save"), "the warning named an unrelated save")


func test_the_delete_body_caps_named_saves() -> void:
	var body := CustomClubsFlow.delete_body(["A", "B", "C", "D", "E"])
	assert_true(body.contains("A, B, C and 2 more"), body)
	assert_eq(LeagueSaveCatalog.custom_club_ids("not json"), [], "junk meta was read as ids")
	assert_eq(LeagueSaveCatalog.custom_club_ids('[{"custom_club_id":"x"},{"y":1},3]'), ["x"],
		"the id parse kept junk entries")


func test_unreadable_files_show_beside_valid_clubs_and_can_be_deleted() -> void:
	CustomClubStore.write(example)
	var out := FileAccess.open(folder.path_join("broken_club.json"), FileAccess.WRITE)
	out.store_string("{\"format\": ")
	out.close()
	var screen := _open()
	assert_eq(screen.clubs.size(), 1, "a broken file hid the valid club")
	assert_eq(screen.invalid.size(), 1, "the broken file is not listed")
	assert_true(str(screen.invalid[0]["error"]).contains("line 1"), "the parse error lost its line")
	assert_false(str(screen.invalid[0]["error"]).contains("empty file"), "a broken file read as empty")
	_tap("bad:broken_club.json")
	assert_eq(shell.confirm.title, "DELETE THIS FILE?", "the file delete did not ask first")
	shell.confirm.press("confirm")
	assert_false(FileAccess.file_exists(folder.path_join("broken_club.json")), "the file stayed")
	assert_eq(shell.clubs.invalid.size(), 0, "the warning block outlived the file")


func test_every_door_is_tappable_and_inside_phone_screens() -> void:
	for i in range(5):
		CustomClubStore.write(CustomClubDefaults.build("Club %d" % i, "modest", "ENG", i))
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		var screen := _open()
		for entry in screen.all_doors():
			var r: Rect2 = (entry["node"] as Control).get_global_rect()
			assert_gte(r.size.y, SegmentButton.HEIGHT - 0.5, "%s is under the tap floor at %s" % [entry["id"], vp])
			assert_gte(r.position.x, 0.0, "%s starts off-screen at %s" % [entry["id"], vp])
			assert_lte(r.end.x, vp.x + 0.5, "%s runs off the right at %s" % [entry["id"], vp])


func test_a_long_list_scrolls_by_wheel_drag_and_keys() -> void:
	for i in range(8):
		CustomClubStore.write(CustomClubDefaults.build("Club %d" % i, "modest", "ENG", i))
	shell.size = Vector2(913, 411)
	var screen := _open()
	assert_gt(screen.max_scroll(), 0.0, "eight cards did not overflow a phone")
	var mid := screen.body_rect().get_center()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	shell.handle_input(wheel, mid)
	assert_gt(screen.scroll, 0.0, "the wheel did not scroll")
	shell.key(KEY_UP)
	assert_eq(screen.scroll, 0.0, "Up did not scroll back")
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	shell.handle_input(down, mid)
	var move := InputEventMouseMotion.new()
	shell.handle_input(move, mid - Vector2(0, 90))
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(up, mid - Vector2(0, 90))
	assert_gt(screen.scroll, 80.0, "a drag did not scroll")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "a drag fired a door")
	var hidden := Vector2(mid.x, screen.body_rect().end.y + 4.0)
	assert_eq(screen.button_at(hidden), "", "a door hit outside the list body")


func test_trackpad_pan_scrolls_the_shelf_through_the_menu_host_input() -> void:
	for i in range(8):
		CustomClubStore.write(CustomClubDefaults.build("Club %d" % i, "modest", "ENG", i))
	shell.size = Vector2(913, 411)
	var screen := _open()
	assert_gt(screen.max_scroll(), 0.0, "eight cards did not overflow a phone")
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 2.0)
	var host := MenuHost.new()
	host.shell = shell
	var forwarded := MenuHostInput.new(host)
	screen.scroll = 0.0
	forwarded.handle(pan, screen.body_rect().get_center())
	assert_almost_eq(screen.scroll, 120.0, 0.01, "the trackpad pan did not scroll the shelf")
	forwarded.handle(pan, screen.body_rect().get_center())
	assert_almost_eq(screen.scroll, 240.0, 0.01, "the shelf did not take the forwarded pan")


func test_an_overflowing_list_leaves_one_exact_gap_and_a_fitting_list_does_not_scroll() -> void:
	for i in range(8):
		CustomClubStore.write(CustomClubDefaults.build("Club %d" % i, "modest", "ENG", i))
	shell.size = Vector2(913, 411)
	var screen := _open()
	var last_bottom := 0.0
	for child in screen._body.get_children():
		var ctrl := child as Control
		last_bottom = maxf(last_bottom, float(ctrl.get_meta("rest_y", 0.0)) + ctrl.size.y)
	assert_gt(screen.max_scroll(), 0.0, "eight cards did not overflow a phone")
	assert_almost_eq(screen._content_h, last_bottom, 0.01,
		"the list content height is not the bottom of its last card")
	var reserve: float = 56.0 + DisplayCaps.safe_bottom(screen.size)
	assert_almost_eq(screen.content_height - screen._content_h, reserve + 24.0, 0.01,
		"the overflowing list did not add the band reserve and one exact 24-unit gap")
	screen.scroll_by(1.0e7)
	assert_almost_eq(last_bottom - screen.scroll,
		screen._body.size.y - reserve - 24.0, 0.01,
		"the scrolled list did not end 24 units above the reserved band")
	assert_almost_eq(screen._body.position.y + last_bottom - screen.scroll,
		screen.size.y - reserve - 24.0,
		0.01, "the last card did not scroll above the reserved band")
	TestScratch.clear(folder)
	CustomClubStore.write(example)
	screen = _open()
	assert_eq(screen.max_scroll(), 0.0, "a one-card list started scrolling")
	assert_almost_eq(screen.content_height, screen._content_h, 0.01,
		"a fitting list added trailing pad")


func test_the_classic_library_column_is_centred() -> void:
	for i in range(3):
		CustomClubStore.write(CustomClubDefaults.build("Club %d" % i, "modest", "ENG", i))
	for vp in [DESK] + PHONES:
		shell.size = vp
		var screen := _open()
		var wide: float = minf(CustomClubsScreenLayout.CARD_MAX_W, vp.x - 48.0)
		var x: float = (vp.x - wide) * 0.5
		var cards: Array = []
		for child in screen._body.get_children():
			var node := child as Control
			if node.name.begins_with("Card_"):
				cards.append(node)
		assert_eq(cards.size(), 3, "the library lost a card at %s" % vp)
		for card in cards:
			var ctrl := card as Control
			assert_almost_eq(ctrl.position.x, x, 0.01,
				"a card left the centred column at %s" % vp)
			assert_almost_eq(ctrl.size.x, wide, 0.01,
				"a card lost the column width at %s" % vp)
			assert_almost_eq(ctrl.size.y, CustomClubsScreenLayout.CARD_H, 0.01,
				"a card lost its classic height at %s" % vp)
	shell.size = DESK


func test_the_classic_library_column_ignores_display_density() -> void:
	for i in range(3):
		CustomClubStore.write(CustomClubDefaults.build("Club %d" % i, "modest", "ENG", i))
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vp in [DESK] + PHONES:
			shell.size = vp
			var screen := _open()
			for child in screen._body.get_children():
				var node := child as Control
				if node.name.begins_with("Card_"):
					row.append([node.position, node.size])
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the library column moved with display density")
	shell.size = DESK


func test_the_crest_bands_follow_the_pattern() -> void:
	var box := Vector2(50, 60)
	assert_eq(CustomClubCrest.bands("solid", box).size(), 0, "solid drew a band")
	assert_eq(CustomClubCrest.bands("halves", box).size(), 1, "halves is not one band")
	assert_eq(CustomClubCrest.bands("stripes", box).size(), 2, "stripes lost a band")
	assert_eq(CustomClubCrest.bands("hoops", box).size(), 2, "hoops lost a band")
	assert_eq(CustomClubCrest.bands("sash", box).size(), 1, "sash is not one band")
	assert_eq(CustomClubCrest.shield(box).size(), 7, "the shield outline drifted")
	var crest := CustomClubCrest.new()
	var club := example.duplicate(true)
	club["colours"]["shorts"] = club["colours"]["primary"]
	crest.show_club(club)
	assert_ne(crest.second, crest.primary, "a clashing second colour was kept")
	crest.free()
