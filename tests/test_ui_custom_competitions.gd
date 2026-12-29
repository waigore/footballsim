extends GdToolsTest


const EXAMPLE := "res://data/custom_competition_example.json"
const CLUB := "res://data/custom_club_example.json"
const CHILD := "6e8a0c2d-4f6b-4d8e-9a1c-3e5a7c9e1b24"
const DESK := Vector2(1600, 900)
const PHONES := [Vector2(913, 411), Vector2(411, 914), Vector2(400, 820)]

var folder := ""
var clubs_folder := ""
var saves := ""
var shell: AppShell = null
var example: Dictionary = {}
var club: Dictionary = {}
var builder: Object = null


class FakeEditor:
	extends RefCounted
	var calls: Array = []

	func open_new() -> void:
		calls.append("new")

	func open_edit(id: String) -> void:
		calls.append("edit:" + id)


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	club = JSON.parse_string(FileAccess.get_file_as_string(CLUB))
	folder = TestScratch.new_dir("ui_custom_competitions")
	clubs_folder = TestScratch.new_dir("ui_custom_competitions_clubs")
	saves = TestScratch.new_dir("ui_custom_competitions_saves")
	CustomCompetitionStore.dir = folder
	CustomClubStore.dir = clubs_folder
	TestScratch.save_dir = saves
	shell = AppShell.new()
	shell.prefs_path = TestScratch.file("ui_custom_competitions.cfg")
	add_child(shell)
	shell.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shell.size = DESK
	builder = shell.comps_flow.editor


func after_all() -> void:
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.save_dir = ""
	TestScratch.release(folder)
	TestScratch.release(clubs_folder)
	TestScratch.release(saves)
	if is_instance_valid(shell):
		shell.queue_free()


func before_each() -> void:
	TestScratch.clear(folder)
	TestScratch.clear(clubs_folder)
	TestScratch.clear(saves)
	CustomClubStore.write(club)
	shell.comps_flow.editor = builder
	shell.size = DESK
	shell.touch = false
	shell.state.confirm_action = "quit"
	shell.confirm.close()
	shell.nav.open_menu(false, false)


func _open() -> CustomCompetitionsScreen:
	shell.comps_flow.open()
	return shell.comps


func _tap(id: String) -> void:
	var r := shell.comps.rect_for(id)
	assert_gt(r.size.x, 0.0, "no door %s" % id)
	shell.click(r.get_center())


func _first(prefix: String) -> String:
	for id in shell.comps.doors.keys():
		if str(id).begins_with(prefix):
			return str(id)
	return ""


func _write(comp: Dictionary) -> void:
	var out := CustomCompetitionStore.write(comp)
	assert_true(out["ok"], str(out["errors"]))


func _save_with(name: String, comps: Array) -> void:
	var db := SQLite.new()
	db.path = saves.path_join(name + ".sqlite")
	assert_true(db.open_db(), "scratch save did not open")
	db.query("CREATE TABLE save_meta (key TEXT PRIMARY KEY, value TEXT);")
	var rows := [["name", name], ["status", "in_progress"],
		["custom_competitions", JSON.stringify(comps)]]
	for row in rows:
		db.query_with_bindings("INSERT INTO save_meta (key, value) VALUES (?, ?);", row)
	db.close_db()


func test_the_menu_carries_a_competitions_door_below_custom_clubs() -> void:
	var ids := MenuLayout.door_ids(false, false)
	assert_eq(ids.find("custom_competitions"), ids.find("custom_clubs") + 1, "the door is not below clubs")
	assert_eq(str(MenuLayout.door_hints(false, false)["custom_competitions"]), "K", "the door has no K key")
	assert_eq(MenuLayout.door_label("custom_competitions"), "CUSTOM COMPETITIONS", "the label drifted")
	shell.click(shell.menu.rect_for("custom_competitions").get_center())
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "the door did not open the list")
	assert_true(shell.key(KEY_ESCAPE), "Esc was not taken by the list")
	assert_eq(shell.screen, AppShell.SCREEN_MENU, "Esc did not go back to the menu")
	assert_true(shell.key(KEY_K), "K was not taken by the menu")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "K did not open the list")
	assert_false(shell.clubs.is_open(), "the clubs list opened too")


func test_an_empty_list_invites_the_first_competition_into_the_builder() -> void:
	var screen := _open()
	assert_true(screen.doors.has("new"), "the empty state has no create door")
	assert_eq((screen.doors["new"] as DoorButton).text, "+  CREATE YOUR FIRST COMPETITION", "the invite drifted")
	_tap("new")
	assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT, "create did not open the builder")
	assert_true(shell.comp_wizard.is_open(), "the builder is hidden")
	assert_eq(str(builder.draft.club["identity"]["name"]), CustomCompetitionDefaults.NAME, "the default name drifted")
	shell.key(KEY_ESCAPE)
	assert_eq(shell.screen, AppShell.SCREEN_CONFIRM, "leaving a new draft did not ask first")
	shell.key(KEY_ESCAPE)
	assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT, "cancel did not resume the builder")
	shell.key(KEY_ESCAPE)
	shell.confirm.press("confirm")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "discard did not return to the list")
	assert_false(shell.comp_wizard.is_open(), "the builder stayed open")
	assert_eq(screen.competitions.size(), 0, "discarding still saved a competition")


func test_the_editor_hook_takes_create_and_edit() -> void:
	_write(example)
	shell.comps_flow.editor = null
	assert_false(_open().doors.has("edit:" + str(example["id"])), "EDIT showed with no builder")
	_tap("new")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "create left the list with no builder")
	var editor := FakeEditor.new()
	shell.comps_flow.editor = editor
	var screen := _open()
	assert_true(screen.doors.has("edit:" + str(example["id"])), "EDIT is missing with a builder")
	_tap("new")
	_tap("edit:" + str(example["id"]))
	assert_eq(editor.calls, ["new", "edit:" + str(example["id"])], "the builder hook was skipped")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "the hook left the screen")


func test_cards_show_badge_kind_and_pyramid_link() -> void:
	_write(example)
	var child := example.duplicate(true)
	child["id"] = CHILD
	child["identity"]["name"] = "Border Reserve"
	child["identity"]["code"] = "BDR"
	child["link"] = {"mode": "attach_below", "parent": "custom:" + str(example["id"])}
	child["rules"]["promotion_places"] = 0
	child["participants"] = (child["participants"] as Array).slice(1)
	for slot in child["participants"]:
		slot["claim"] = false
	child["rules"]["clubs"] = 5
	_write(child)
	var cup := CustomCompetitionDefaults.blank("cup", 7)
	cup["identity"]["name"] = "Zeta Cup"
	_write(cup)
	var screen := _open()
	var by_name := {}
	for row in screen.competitions:
		by_name[str(row["name"])] = str(row["detail"])
	assert_eq(by_name["Border League"], "LEAGUE · ENG Tier 6 → NL · 6 clubs · 10 MD", "the league link drifted")
	assert_true(by_name["Border Reserve"].begins_with("LEAGUE · ENG Tier 7 → BDL"), by_name["Border Reserve"])
	assert_eq(by_name["Zeta Cup"], "CUP · ENG · 8 clubs · 3 rounds", "the cup summary drifted")
	var badge := screen.get_node("Body").get_child(0).get_node("Badge") as Panel
	assert_eq((badge.get_node("Code") as Label).text, "BDL", "the badge lost the code")
	var box := badge.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color.to_html(false), "2a6f97", "the badge lost the accent")


func test_replace_tier_and_supercup_summaries() -> void:
	var ctx := CustomCompetitionSchema.context({"custom_clubs": {}})
	var swap := example.duplicate(true)
	swap["link"] = {"mode": "replace_tier", "replaces": "L2"}
	assert_eq(CustomCompetitionsFlow.summary(swap, ctx), "LEAGUE · ENG Tier 4 ⇄ L2 · 6 clubs · 10 MD")
	var lost := example.duplicate(true)
	lost["link"] = {"mode": "attach_below", "parent": "custom:gone"}
	assert_true(CustomCompetitionsFlow.summary(lost, ctx).begins_with("LEAGUE · ENG · "), "a dangling link")
	var super_cup := CustomCompetitionDefaults.blank("supercup", 3, "Narnia")
	assert_eq(CustomCompetitionsFlow.summary(super_cup, ctx), "SUPERCUP · Narnia · 2 clubs · 1 round")


func test_duplicate_adds_a_copy_and_delete_asks_first() -> void:
	_write(example)
	_open()
	_tap(_first("dup:"))
	assert_eq(CustomCompetitionStore.list()["competitions"].size(), 2, "DUPLICATE did not add a copy")
	var target := _first("del:")
	_tap(target)
	assert_eq(shell.screen, AppShell.SCREEN_CONFIRM, "DELETE did not ask first")
	assert_eq(shell.confirm.title, "DELETE COMPETITION?", "the confirm title drifted")
	assert_eq(shell.confirm.body, CustomCompetitionsFlow.delete_body([], "competition"), "unused warned")
	shell.key(KEY_ESCAPE)
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "cancel did not return to the list")
	_tap(target)
	shell.confirm.press("confirm")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "confirm did not return to the list")
	assert_eq(CustomCompetitionStore.list()["competitions"].size(), 1, "confirm did not delete")


func test_delete_names_up_to_three_saves_that_use_the_competition() -> void:
	_write(example)
	var id := str(example["id"])
	for name in ["Save A", "Save B", "Save C", "Save D", "Save E"]:
		_save_with(name, [{"custom_competition_id": id, "fingerprint": "abc"}])
	_save_with("Other Save", [{"custom_competition_id": "someone-else", "fingerprint": "abc"}])
	var users := LeagueSaveCatalog.referencing_competition(id)
	assert_eq(users.size(), 5, "the scan missed a save")
	assert_false(users.has("Other Save"), "the scan over-matched")
	_open()
	_tap("del:" + id)
	assert_true(shell.confirm.body.contains("will no longer load"), shell.confirm.body)
	assert_true(shell.confirm.body.contains(" and 2 more."), shell.confirm.body)
	assert_false(shell.confirm.body.contains("Other Save"), "the warning named an unrelated save")


func test_save_meta_competition_ids_skip_junk() -> void:
	assert_eq(LeagueSaveCatalog.custom_competition_ids("not json"), [], "junk meta was read as ids")
	assert_eq(LeagueSaveCatalog.custom_competition_ids(
		'[{"custom_competition_id":"x","fingerprint":"f"},{"custom_club_id":"y"},3]'), ["x"])
	_save_with("Plain", [])
	var row: Dictionary = LeagueSaveCatalog.list()[0]
	assert_eq(row["custom_competitions"], [], "an empty list read as ids")


func test_unreadable_files_show_beside_valid_competitions_and_can_be_deleted() -> void:
	_write(example)
	var out := FileAccess.open(folder.path_join("broken.json"), FileAccess.WRITE)
	out.store_string("{\"format\": ")
	out.close()
	var screen := _open()
	assert_eq(screen.competitions.size(), 1, "a broken file hid the valid competition")
	assert_eq(screen.invalid.size(), 1, "the broken file is not listed")
	assert_true(str(screen.invalid[0]["error"]).contains("line 1"), "the parse error lost its line")
	_tap("bad:broken.json")
	assert_eq(shell.confirm.title, "DELETE THIS FILE?", "the file delete did not ask first")
	shell.confirm.press("confirm")
	assert_false(FileAccess.file_exists(folder.path_join("broken.json")), "the file stayed")
	assert_eq(shell.comps.invalid.size(), 0, "the warning block outlived the file")


func test_every_door_is_tappable_and_inside_phone_screens() -> void:
	_write(example)
	for i in range(4):
		var comp := CustomCompetitionDefaults.blank("league", i)
		comp["identity"]["name"] = "League %d" % i
		_write(comp)
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		var screen := _open()
		for entry in screen.all_doors():
			var r: Rect2 = (entry["node"] as Control).get_global_rect()
			assert_gte(r.size.y, SegmentButton.HEIGHT - 0.5, "%s is under the tap floor at %s" % [entry["id"], vp])
			assert_gte(r.position.x, 0.0, "%s starts off-screen at %s" % [entry["id"], vp])
			assert_lte(r.end.x, vp.x + 0.5, "%s runs off the right at %s" % [entry["id"], vp])
		var title := screen.get_node("Title") as Label
		var px := title.get_theme_font_size("font_size")
		var wide := title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		assert_lte(wide, title.size.x + 0.5, "the title is clipped at %s" % vp)


func test_a_long_list_scrolls_by_wheel_drag_and_keys() -> void:
	for i in range(8):
		var comp := CustomCompetitionDefaults.blank("league", i)
		comp["identity"]["name"] = "League %d" % i
		_write(comp)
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
	shell.key(KEY_PAGEDOWN)
	assert_gt(screen.scroll, 0.0, "Page Down did not scroll")
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	shell.handle_input(down, mid)
	shell.handle_input(InputEventMouseMotion.new(), mid - Vector2(0, 90))
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(up, mid - Vector2(0, 90))
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "a drag fired a door")


func test_an_overflowing_competitions_list_leaves_one_exact_gap() -> void:
	for i in range(8):
		var comp := CustomCompetitionDefaults.blank("league", i)
		comp["identity"]["name"] = "League %d" % i
		_write(comp)
	shell.size = Vector2(913, 411)
	var screen := _open()
	var last_bottom := 0.0
	for child in screen._body.get_children():
		var ctrl := child as Control
		last_bottom = maxf(last_bottom, float(ctrl.get_meta("rest_y", 0.0)) + ctrl.size.y)
	assert_gt(screen.max_scroll(), 0.0, "eight competition cards did not overflow a phone")
	assert_almost_eq(screen._content_h, last_bottom, 0.01,
		"the competitions content height is not the bottom of its last card")
	var reserve: float = 56.0 + DisplayCaps.safe_bottom(screen.size)
	assert_almost_eq(screen.content_height - screen._content_h, reserve + 24.0, 0.01,
		"the competitions list did not add the band reserve and one exact 24-unit trailing gap")
	screen.scroll_by(1.0e7)
	assert_almost_eq(last_bottom - screen.scroll,
		screen._body.size.y - reserve - 24.0, 0.01,
		"the scrolled competitions list did not end 24 units above the reserved band")
	assert_almost_eq(screen._body.position.y + last_bottom - screen.scroll,
		screen.size.y - reserve - 24.0,
		0.01, "the last competition card did not scroll above the reserved band")


func test_the_classic_competitions_column_ignores_display_density() -> void:
	_write(example)
	for i in range(3):
		var comp := CustomCompetitionDefaults.blank("league", i)
		comp["identity"]["name"] = "League %d" % i
		_write(comp)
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
	assert_eq(seen[0], seen[1], "the competitions column moved with display density")
	shell.size = DESK


func test_the_classic_competitions_column_is_centred() -> void:
	_write(example)
	for i in range(3):
		var comp := CustomCompetitionDefaults.blank("league", i)
		comp["identity"]["name"] = "League %d" % i
		_write(comp)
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
		assert_eq(cards.size(), 4, "the competitions library lost a card at %s" % vp)
		for card in cards:
			var ctrl := card as Control
			assert_almost_eq(ctrl.position.x, x, 0.01,
				"a card left the centred column at %s" % vp)
			assert_almost_eq(ctrl.size.x, wide, 0.01,
				"a card lost the column width at %s" % vp)
			assert_almost_eq(ctrl.size.y, CustomClubsScreenLayout.CARD_H, 0.01,
				"a card lost its classic height at %s" % vp)
	shell.size = DESK
