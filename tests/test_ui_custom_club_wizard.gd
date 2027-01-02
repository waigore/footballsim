extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const DESK := Vector2(1600, 900)
const PHONES := [Vector2(913, 411), Vector2(411, 914)]


class PanMenus extends RefCounted:
	var shell: AppShell = null

	func handle_input(event: InputEvent, screen_point: Vector2) -> bool:
		if shell == null:
			return false
		return shell.handle_input(event, screen_point / maxf(shell.ui_scale, 0.001))


class PanGame extends RefCounted:
	var prematch = null
	var wiki_host = null
	var select_open := false
	var menus: PanMenus = null


var folder := ""
var shell: AppShell = null
var example: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	folder = TestScratch.new_dir("ui_club_wizard")
	CustomClubStore.dir = folder
	shell = AppShell.new()
	shell.prefs_path = TestScratch.file("ui_club_wizard.cfg")
	add_child(shell)
	shell.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shell.size = DESK


func after_all() -> void:
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)
	if is_instance_valid(shell):
		shell.queue_free()


func before_each() -> void:
	TestScratch.clear(folder)
	shell.size = DESK
	shell.ui_scale = 1.0
	shell.touch = false
	shell.state.confirm_action = "quit"
	shell.confirm.close()
	shell.nav.open_menu(false, false)
	CustomClubStore.write(example)


func _edit() -> CustomClubDraft:
	shell.clubs_flow.open()
	shell.clubs_flow.press("edit:" + str(example["id"]))
	return shell.wizard_flow.draft


func _new() -> CustomClubDraft:
	shell.clubs_flow.open()
	shell.clubs_flow.press("new")
	return shell.wizard_flow.draft


func _tap(id: String) -> void:
	var node: Control = _door(id)
	assert_true(node != null, "no door %s on step %d" % [id, shell.wizard_flow.draft.step + 1])
	if node != null:
		shell.click(node.get_global_rect().get_center())


func _goto(step: int) -> void:
	shell.wizard_flow.press("step:%d" % step)
	assert_eq(shell.wizard_flow.draft.step, step, "could not move to step %d" % (step + 1))


func _door(id: String) -> Control:
	for entry in shell.wizard.all_doors():
		if str(entry["id"]) == id:
			return entry["node"]
	for form in [shell.wizard.inspector_form, shell.wizard.form]:
		var node: Control = form.doors.get(id, null)
		if node == null:
			continue
		form.scroll_by(-1.0e7)
		while not form._scroll_clip.get_global_rect().encloses(
				node.get_global_rect()) and form.scroll < form.max_scroll():
			form.scroll_by(8.0)
		return node
	return null


func _row_label(rows: Array, label: String) -> Dictionary:
	for raw in rows:
		if str((raw as Dictionary).get("label", "")) == label:
			return raw
	return {}


func _type(text: String) -> void:
	for ch in text:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = ch.unicode_at(0)
		shell.handle_input(event, Vector2.ZERO)


func _key(code: int) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	shell.handle_input(event, Vector2.ZERO)


func test_edit_opens_the_club_and_the_rail_reaches_every_step() -> void:
	var draft := _edit()
	assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT, "EDIT did not open the wizard")
	assert_true(draft.title().begins_with("EDIT CLUB: Redwood Athletic"), draft.title())
	assert_false(draft.dirty(), "an untouched club reads as dirty")
	assert_eq(shell.wizard.rail.size(), 9, "the rail lost a step")
	_tap("next")
	assert_eq(draft.step, 1, "NEXT STEP did not advance")
	_tap("step:4")
	assert_eq(draft.step, 4, "the rail did not jump to Squad")
	_key(KEY_RIGHT)
	assert_eq(draft.step, 5, "Right did not advance")
	assert_true(shell.wizard.button_at(Vector2.ZERO) == "", "a corner hit a door")
	_tap("prev")
	assert_eq(draft.step, 4, "PREV STEP did not go back")
	assert_true(shell.wizard.wide_layout(), "the desk did not use two panes")


func test_typing_edits_fields_and_errors_block_save() -> void:
	var draft := _edit()
	_tap("edit:identity/abbr")
	assert_eq(draft.focus, "identity/abbr", "the field did not take focus")
	for i in range(3):
		_key(KEY_BACKSPACE)
	_type("x")
	assert_eq(draft.read("identity/abbr"), "X", "abbr did not upper-case")
	_key(KEY_ENTER)
	assert_eq(draft.focus, "", "Enter did not blur")
	assert_false(draft.errors_for(0).is_empty(), "a one-letter abbr passed")
	assert_true(shell.wizard.form.rows[1]["kind"] == "note", "no inline error on the step")
	assert_true(str(shell.wizard.rail[0].text).ends_with("!"), "the rail did not flag the step")
	assert_eq(shell.wizard.button_at(_door("back").get_global_rect().get_center()), "back", "")
	assert_false(shell.wizard_flow.save(), "an invalid club saved")
	_tap("edit:identity/abbr")
	_type("Y")
	_tap("edit:identity/abbr")
	assert_eq(draft.focus, "", "a second tap did not blur")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_tap("nation:identity/nation")
	assert_eq(draft.nation_open, "identity/nation", "the nation trigger did not open the picker")
	_type("gha")
	_tap("nation:pick:GHA")
	assert_eq(draft.read("identity/nation"), "GHA", "the nation picker did not write the code")


func test_colours_stadium_and_academy_controls_write_the_draft() -> void:
	var draft := _edit()
	_tap("step:1")
	_tap("colour:toggle:colours/primary")
	assert_eq(draft.colour_open, "colours/primary", "the colour picker did not open")
	_tap("colour:swatch:colours/primary:5")
	assert_eq(draft.read("colours/primary"), "#00a650", "the quick swatch missed")
	assert_eq(shell.wizard._pane.home.shirt, Color("#00a650"), "the kit preview did not follow")
	_tap("colour:done:colours/primary")
	assert_eq(draft.colour_open, "", "DONE did not close the colour picker")
	_tap("pick:colours/pattern=hoops")
	assert_eq(draft.read("colours/pattern"), "hoops", "the pattern pick missed")
	assert_eq(shell.wizard._pane.crest.pattern, "hoops", "the crest preview did not follow")
	_tap("act:auto")
	assert_true(draft.club["colours"].has("dark"), "manual colours did not appear")
	assert_true(shell.wizard.form.doors.has("colour:toggle:colours/text"), "no text colour row")
	_tap("act:auto")
	assert_false(draft.club["colours"].has("dark"), "auto did not clear the extras")
	_tap("step:2")
	draft.write("stadium/capacity", CustomClubSchema.MAX_CAPACITY - 10)
	shell.wizard_flow.refresh()
	_tap("inc:stadium/capacity")
	assert_eq(int(draft.read("stadium/capacity")), CustomClubSchema.MAX_CAPACITY, "capacity overran")
	_tap("edit:stadium/capacity")
	_type("z")
	assert_eq(int(draft.read("stadium/capacity")), CustomClubSchema.MAX_CAPACITY, "a letter entered")
	_tap("step:7")
	for i in range(6):
		_tap("dec:academy/facilities")
	assert_eq(int(draft.read("academy/facilities")), 1, "the academy fell below 1")


func _picker_for(path: String) -> ColourPickerPanel:
	for raw in shell.wizard.form._holders:
		var picker := (raw as Control).get_node_or_null("ColourPicker") as ColourPickerPanel
		if picker != null and picker.path == path:
			return picker
	return null


func _has_note(text: String) -> bool:
	for raw in shell.wizard.form.rows:
		var row: Dictionary = raw
		if str(row.get("label", "")).contains(text):
			return true
	return false


func _drag_sv(picker: ColourPickerPanel, unit: Vector2, release_after: bool = true) -> void:
	var sv := picker.get_node("Picker/SV") as Control
	var rect := sv.get_global_rect()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	shell.handle_input(press, rect.position + Vector2(rect.size.x * 0.1, rect.size.y * 0.1))
	var motion := InputEventMouseMotion.new()
	shell.handle_input(motion, rect.position + Vector2(rect.size.x * unit.x, rect.size.y * unit.y))
	if release_after:
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		shell.handle_input(release, rect.position + Vector2(rect.size.x * unit.x, rect.size.y * unit.y))


func _drag_hue(picker: ColourPickerPanel, x_unit: float, release_after: bool = true) -> void:
	var hue := picker.get_node("Picker/Hue") as Control
	var rect := hue.get_global_rect()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	shell.handle_input(press, rect.position + Vector2(rect.size.x * 0.05, rect.size.y * 0.5))
	var motion := InputEventMouseMotion.new()
	shell.handle_input(motion, rect.position + Vector2(rect.size.x * x_unit, rect.size.y * 0.5))
	if release_after:
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		shell.handle_input(release, rect.position + Vector2(rect.size.x * x_unit, rect.size.y * 0.5))


func test_inline_colour_picker_live_drag_hex_input_and_close() -> void:
	var draft := _edit()
	_tap("step:1")
	_tap("colour:toggle:colours/primary")
	assert_eq(draft.colour_open, "colours/primary")
	var picker := _picker_for("colours/primary")
	assert_not_null(picker)
	assert_true(picker.expanded)
	var xs := {}
	for i in range(16):
		var swatch := shell.wizard.form.doors.get(
			"colour:swatch:colours/primary:%d" % i, null) as Control
		assert_not_null(swatch, "quick swatch %d is missing" % i)
		assert_gte(swatch.size.y, 43.5, "quick swatch %d is under 44u" % i)
		xs[roundi(swatch.get_global_rect().position.x)] = true
	assert_eq(xs.size(), 8, "the wide picker swatches are not eight columns")
	var card_rect := picker._card.get_global_rect()
	for node_path in ["Picker/SV", "Picker/HexField", "Picker/LiveSwatch", "Picker/Done"]:
		var child := picker.get_node(node_path) as Control
		assert_true(card_rect.encloses(child.get_global_rect()),
			"%s spilled outside the colour picker card" % node_path)
	assert_gte(picker._hue_tex_rect.size.y, 44.0, "the hue bar has no 44u grab zone")
	var hue_probe := picker._card.get_global_rect().position \
		+ picker._hue_tex_rect.position + Vector2(4.0, 4.0)
	assert_false(picker.pad_at(hue_probe).is_empty(), "the hue grab zone misses near its edge")
	var scroll_before := shell.wizard.form.scroll
	var sv_rect := (picker.get_node("Picker/SV") as Control).get_global_rect()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	shell.handle_input(press, sv_rect.position + Vector2(sv_rect.size.x * 0.2,
		sv_rect.size.y * 0.2))
	var motion := InputEventMouseMotion.new()
	var at := sv_rect.position + Vector2(sv_rect.size.x * 0.8, sv_rect.size.y * 0.7)
	shell.handle_input(motion, at)
	var want := "#" + Color.from_hsv(picker.hue, 0.8, 0.3).to_html(false)
	assert_eq(str(draft.read("colours/primary")), want, "the SV drag did not write the colour")
	assert_eq(shell.wizard._pane.home.shirt, Color(want), "the kit preview lagged the SV drag")
	assert_eq(shell.wizard.form.scroll, scroll_before, "the SV drag scrolled the form")
	assert_eq(_picker_for("colours/primary"), picker, "the SV drag rebuilt the form")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(release, at)
	picker = _picker_for("colours/primary")
	assert_not_null(picker)
	assert_true(picker.expanded, "releasing the SV drag closed the picker")
	_drag_hue(picker, 0.5)
	assert_almost_eq(Color.from_string(str(draft.read("colours/primary")),
		Color.WHITE).h, 0.5, 0.03, "the hue drag did not change hue")
	draft.write("colours/primary", "#000000")
	shell.wizard_flow.refresh()
	picker = _picker_for("colours/primary")
	_drag_sv(picker, Vector2(1.0, 1.0))
	picker = _picker_for("colours/primary")
	assert_eq(str(draft.read("colours/primary")), "#000000")
	_drag_hue(picker, 0.5)
	picker = _picker_for("colours/primary")
	assert_eq(str(draft.read("colours/primary")), "#000000", "dragging hue moved off black")
	assert_almost_eq(picker.hue, 0.5, 0.04, "the hue jumped back while dragging black")
	_drag_sv(picker, Vector2(0.95, 0.05))
	picker = _picker_for("colours/primary")
	var picked := Color.from_string(str(draft.read("colours/primary")), Color.WHITE)
	assert_almost_eq(picked.h, 0.5, 0.05, "dragging SV from black lost the chosen hue")
	_tap("colour:hex:colours/primary")
	assert_eq(draft.colour_hex_path, "colours/primary")
	_type("#12345")
	assert_eq(str(draft.read("colours/primary")), "#" + picked.to_html(false),
		"an incomplete hex corrupted the colour")
	_type("6")
	assert_eq(str(draft.read("colours/primary")), "#123456", "valid hex did not apply live")
	assert_eq(shell.wizard._pane.home.shirt, Color("#123456"), "hex did not repaint the preview")
	_key(KEY_BACKSPACE)
	assert_eq(str(draft.read("colours/primary")), "#123456",
		"backspacing to incomplete hex corrupted the colour")
	_key(KEY_ESCAPE)
	assert_eq(draft.colour_hex_path, "", "Esc kept hex editing focused")
	assert_eq(draft.colour_open, "", "Esc did not close the colour picker")
	_tap("colour:toggle:colours/primary")
	_tap("colour:done:colours/primary")
	assert_eq(draft.colour_open, "", "DONE did not close the colour picker")


func test_inline_colour_picker_reflows_swatches_when_the_form_resizes() -> void:
	shell.touch = true
	shell.size = DESK
	var draft := _edit()
	_tap("step:1")
	_tap("colour:toggle:colours/primary")
	var picker := _picker_for("colours/primary")
	assert_eq(picker._cols, 8, "the desktop picker did not start in eight columns")
	shell.size = Vector2(411, 914)
	shell.wizard_flow.refresh()
	picker = _picker_for("colours/primary")
	assert_eq(picker._cols, 4, "the resized picker kept eight columns")
	assert_eq(picker._rows, 4, "the resized picker kept two rows")
	var card_rect := picker._card.get_global_rect()
	assert_true(card_rect.encloses((picker._done as Control).get_global_rect()),
		"the resized picker DONE spilled outside the card")
	var sw0 := (shell.wizard.form.doors["colour:swatch:colours/primary:0"] as Control).get_global_rect()
	var sw1 := (shell.wizard.form.doors["colour:swatch:colours/primary:1"] as Control).get_global_rect()
	assert_eq(sw1.position.y, sw0.position.y, "the resized swatches did not share the first row")
	draft.write("colours/primary", "#000000")
	shell.wizard_flow.discard()


func test_inline_colour_picker_fits_phones_with_44u_swatches() -> void:
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		var draft := _edit()
		_tap("step:1")
		_tap("colour:toggle:colours/primary")
		var picker := _picker_for("colours/primary")
		assert_not_null(picker)
		var design: Vector2 = shell.design_vp()
		var form := shell.wizard.form
		if form.size.x < 440.0:
			assert_eq(picker._cols, 4, "the narrow picker is not four columns at %s" % vp)
		else:
			assert_eq(picker._cols, 8, "the wide form did not keep eight columns at %s" % vp)
		for id in form.doors.keys():
			if not str(id).begins_with("colour:"):
				continue
			var r: Rect2 = (form.doors[id] as Control).get_global_rect()
			assert_gte(r.size.y, 43.5, "%s is under the tap floor at %s" % [str(id), vp])
			assert_gte(r.position.x, -0.5, "%s starts off-screen at %s" % [str(id), vp])
			assert_lte(r.end.x, design.x + 0.5, "%s runs off the right at %s" % [str(id), vp])
		var sw0 := (form.doors["colour:swatch:colours/primary:0"] as Control).get_global_rect()
		var sw1 := (form.doors["colour:swatch:colours/primary:1"] as Control).get_global_rect()
		var sw_next := (form.doors["colour:swatch:colours/primary:%d"
			% (4 if form.size.x < 440.0 else 8)] as Control).get_global_rect()
		assert_eq(sw1.position.y, sw0.position.y, "phone swatches did not share the first row")
		assert_gt(sw_next.position.y, sw1.position.y, "phone swatches did not wrap into rows")
		draft.write("colours/primary", "#000000")
		shell.wizard_flow.discard()


func test_colour_hex_field_uses_soft_keyboard_on_touch() -> void:
	var seen := {}
	SoftKeyboard.on_show = func(text: String, _frame: Rect2, max_length: int) -> void:
		seen["text"] = text
		seen["max"] = max_length
	SoftKeyboard.on_hide = func() -> void:
		seen.clear()
	shell.touch = true
	shell.size = Vector2(411, 914)
	var draft := _edit()
	_tap("step:1")
	_tap("colour:toggle:colours/primary")
	seen.clear()
	_tap("colour:hex:colours/primary")
	assert_eq(str(seen.get("text", "")), str(draft.read("colours/primary")),
		"the soft keyboard did not read the hex field")
	assert_eq(int(seen.get("max", 0)), 7, "the soft keyboard had the wrong hex limit")
	_tap("colour:done:colours/primary")
	assert_true(seen.is_empty(), "closing the picker kept the soft keyboard")
	SoftKeyboard.on_show = Callable()
	SoftKeyboard.on_hide = Callable()
	shell.wizard_flow.discard()


func test_away_kits_add_edit_move_remove_preview_and_review() -> void:
	var draft := _edit()
	_tap("step:1")
	var colours: Dictionary = draft.club["colours"]
	assert_false(colours.has("away_kits"), "the example already had away kits")
	assert_true(_has_note("Away kits are optional"), "the optional away-kits note is missing")
	_tap("act:away_add")
	assert_eq(draft.away_open, 0, "the new away kit did not expand")
	assert_eq(CustomClubAwayKits.list(colours).size(), 1)
	assert_false(_has_note("Away kits are optional"), "the optional note stayed after adding")
	var kit0: Dictionary = CustomClubAwayKits.list(colours)[0]
	assert_false(CustomClubAwayKits.clashes_with_home(colours, kit0),
		"the first default away kit clashes with Home")
	assert_true(shell.wizard._pane.aways[0].visible, "the desktop preview lost Away 1")
	assert_true(shell.wizard._pane.away_caps[0].visible)
	assert_true(shell.wizard.form.doors.has("colour:toggle:colours/away_kits/0/shirt"))
	_tap("colour:toggle:colours/away_kits/0/shirt")
	_tap("colour:swatch:colours/away_kits/0/shirt:8")
	assert_eq(str(draft.read("colours/away_kits/0/shirt")), "#1d428a")
	assert_eq(shell.wizard._pane.aways[0].shirt, Color("#1d428a"))
	_tap("colour:done:colours/away_kits/0/shirt")
	_tap("pick:colours/away_kits/0/pattern=hoops")
	assert_eq(str(draft.read("colours/away_kits/0/pattern")), "hoops")
	assert_true(_has_note("AWAY 1 · Hoops"), "the away-kit summary lost its pattern")
	draft.write("colours/away_kits/0/shirt", "#c8102e")
	shell.wizard_flow.refresh()
	assert_true(_has_note("Away 1 shirt clashes"), "the home-clash warning is missing")
	draft.write("colours/away_kits/0/shirt", "#1d428a")
	shell.wizard_flow.refresh()
	_tap("act:away_add")
	assert_eq(draft.away_open, 1)
	assert_eq(CustomClubAwayKits.list(colours).size(), 2)
	assert_true(shell.wizard.form.doors.has("act:away_up:1"))
	var before_order: Array = CustomClubAwayKits.list(colours)
	_tap("act:away_up:1")
	assert_eq(draft.away_open, 0)
	assert_eq(CustomClubAwayKits.list(colours)[0], before_order[1], "MOVE UP lost the kit")
	_tap("act:away_add")
	assert_eq(draft.away_open, 2)
	assert_eq(CustomClubAwayKits.list(colours).size(), 3)
	assert_false(shell.wizard.form.doors.has("act:away_add"), "ADD stayed live at three kits")
	assert_true(shell.wizard.form.doors.has("act:away_up:2"))
	for i in range(3):
		assert_true(shell.wizard._pane.aways[i].visible, "desktop preview lost Away %d" % (i + 1))
	_tap("act:away_remove:2")
	assert_eq(CustomClubAwayKits.list(colours).size(), 2, "REMOVE did not drop the kit")
	assert_eq(draft.away_open, -1)
	_tap("away:toggle:0")
	assert_eq(draft.away_open, 0, "the away-kit summary did not expand")
	_tap("away:toggle:0")
	assert_eq(draft.away_open, -1, "the away-kit summary did not collapse")
	_tap("step:1")
	draft.write("colours/away_kits/0/pattern", "stripes")
	shell.wizard_flow.refresh()
	assert_true(_has_note("AWAY 1 · Stripes"), "the summary did not follow pattern edits")
	_tap("step:8")
	assert_true(_rows_text().contains("Away kits 2 configured"), _rows_text())
	_tap("save")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "save did not return to the list")
	assert_eq(shell.clubs.banner_text, "✓ Saved \"Redwood Athletic\"", "no saved banner")
	var stored := CustomClubStore.read(str(example["id"]))
	assert_true(stored["ok"], str(stored["errors"]))
	assert_eq((stored["club"]["colours"]["away_kits"] as Array).size(), 2)
	assert_eq(str(stored["club"]["colours"]["away_kits"][1]["pattern"]), "hoops")


func test_away_kits_preview_strip_and_wide_pane_fit() -> void:
	var draft := _edit()
	_tap("step:1")
	var pane_rect := shell.wizard._pane.get_global_rect()
	_tap("act:away_add")
	_tap("act:away_add")
	_tap("act:away_add")
	assert_eq(CustomClubAwayKits.list(draft.club["colours"]).size(), 3)
	for i in range(3):
		assert_true(pane_rect.encloses((shell.wizard._pane.aways[i] as Control).get_global_rect()),
			"Away %d escaped the desktop pane" % (i + 1))
		assert_true(pane_rect.encloses((shell.wizard._pane.away_caps[i] as Control).get_global_rect()))
	var status := shell.wizard._pane.status.get_global_rect()
	var caps_bottom := (shell.wizard._pane.away_caps[0] as Control).get_global_rect().end.y
	assert_gte(status.position.y - caps_bottom, 11.5, "the away row touches the status copy")
	shell.touch = true
	shell.size = Vector2(411, 914)
	shell.wizard_flow.refresh()
	assert_eq(shell.wizard.strip_h, 104.0, "the portrait strip did not grow for away kits")
	var strip := shell.wizard._pane.get_global_rect()
	for i in range(3):
		assert_true(strip.encloses((shell.wizard._pane.aways[i] as Control).get_global_rect()),
			"Away %d escaped the portrait strip" % (i + 1))
	var st := shell.wizard._pane.status.get_global_rect()
	assert_gte(st.position.y, (shell.wizard._pane.aways[0] as Control).get_global_rect().end.y,
		"portrait status overlaps the away-kit row")
	assert_true(strip.encloses(st), "portrait status escaped the strip")
	(draft.club["colours"] as Dictionary).erase("away_kits")
	draft.away_open = -1
	shell.wizard_flow.refresh()
	assert_eq(shell.wizard.strip_h, 88.0, "the empty portrait strip grew")
	(draft.club["colours"] as Dictionary)["away_kits"] = [
		{"shirt": "#f4f4f2", "shorts": "#141a1f", "pattern": "solid"},
		{"shirt": "#6cabdd", "shorts": "#ffffff", "pattern": "hoops"},
		{"shirt": "#f2d24b", "shorts": "#141a1f", "pattern": "sash"}]
	shell.size = Vector2(913, 411)
	shell.wizard_flow.refresh()
	assert_eq(shell.wizard.strip_h, 88.0, "the landscape strip grew past 88")
	strip = shell.wizard._pane.get_global_rect()
	var st_land := shell.wizard._pane.status.get_global_rect()
	assert_true(strip.encloses(st_land))
	for i in range(3):
		var kit_rect: Rect2 = (shell.wizard._pane.aways[i] as Control).get_global_rect()
		assert_true(strip.encloses(kit_rect), "landscape Away %d escaped" % (i + 1))
		assert_false(kit_rect.intersects(st_land), "landscape Away %d overlaps status" % (i + 1))
	shell.wizard_flow.discard()


func _rows_text() -> String:
	var out: Array = []
	for raw in shell.wizard.form.rows:
		var row: Dictionary = raw
		out.append("%s %s" % [str(row.get("label", "")), str(row.get("value", ""))])
	return "\n".join(out)


func test_stature_shows_league_neutral_descriptors_and_syncs_squad() -> void:
	var draft := _new()
	_tap("step:3")
	var descriptors := _rows_text()
	assert_true(descriptors.contains("using its 28,000-seat stadium"), descriptors)
	assert_true(descriptors.contains("Set overrides when placing the club."), descriptors)
	assert_true(descriptors.contains("1.00×"), descriptors)
	assert_true(descriptors.contains("55% of revenue"), descriptors)
	assert_true(descriptors.contains("15% of revenue + league prize"), descriptors)
	assert_true(descriptors.contains("74 OVR"), descriptors)
	assert_true(descriptors.contains(
		"Facilities 3/5 (Average) · Coaching 3/5 (Average) · Mentoring 3/5 (Average)"),
		descriptors)
	assert_true(descriptors.contains(AcademyGradeEffects.STATURE_NOTE), descriptors)
	assert_false(descriptors.contains("£"), "Step 4 still showed pound figures: %s" % descriptors)
	assert_false(descriptors.contains("Preview at Premier League scale"),
		"Step 4 kept the league preview note")
	assert_false(shell.wizard.form.doors.has("edit:finance_overrides/reputation"),
		"Step 4 still had finance override inputs")
	assert_false(shell.wizard.form.doors.has("act:regen"), "Step 4 still has REGENERATE")
	var squad: Array = draft.club["players"].duplicate(true)
	_tap("pick:stature=giant")
	assert_eq(draft.club["stature"], "giant", "the stature pick missed")
	descriptors = _rows_text()
	assert_true(descriptors.contains("1.35×"), descriptors)
	assert_true(descriptors.contains("85 OVR"), descriptors)
	assert_true(descriptors.contains(
		"Facilities 5/5 (Elite) · Coaching 5/5 (Elite) · Mentoring 5/5 (Elite)"), descriptors)
	assert_false(draft.squad_customized, "a fresh squad started customised")
	assert_ne(draft.club["players"], squad, "an untouched squad did not auto-regenerate")
	assert_eq(draft.club["players"], CustomClubSquad.generate(CustomClubStature.strength("giant"),
		"ENG", str(draft.read("tactics/formation")), int(draft.read("squad_seed"))),
		"the auto-regenerated squad did not use the stature strength")
	assert_false(shell.wizard.form.doors.has("act:regen"), "Step 4 still has REGENERATE")
	var kept: Array = draft.club["players"].duplicate(true)
	_tap("pick:stature=giant")
	assert_eq(draft.club["players"], kept, "tapping the same stature changed the squad")
	_tap("step:4")
	_tap("player:0")
	_tap("edit:players/0/name")
	_type("X")
	assert_true(draft.squad_customized, "a player edit did not mark the squad customised")
	kept = draft.club["players"].duplicate(true)
	_tap("step:3")
	_tap("pick:stature=minnow")
	assert_eq(draft.club["players"], kept, "a customised squad was overwritten")
	assert_true(draft.squad_kept_notice, "the kept-squad notice did not raise")
	assert_true(shell.wizard.form.rows.any(func(row): return str((row as Dictionary).get(
		"label", "")).contains("Custom squad kept")), "no kept-squad notice row")
	_tap("step:4")
	_tap("act:regen")
	assert_false(draft.squad_customized, "REGENERATE did not reset the custom flag")
	assert_eq(draft.club["players"].size(), CustomClubSquad.SIZE, "REGENERATE lost players")
	assert_eq(draft.club["players"], CustomClubSquad.generate(
		CustomClubStature.strength("minnow"), "ENG", str(draft.read("tactics/formation")),
		int(draft.read("squad_seed"))), "REGENERATE ignored the stature strength")
	_tap("step:3")
	assert_false(draft.squad_kept_notice, "REGENERATE left the kept-squad notice")


func test_stature_syncs_untouched_academy_grades_for_new_clubs() -> void:
	var draft := _new()
	_tap("step:3")
	var stadium: Dictionary = draft.club["stadium"].duplicate(true)
	assert_false(draft.academy_customized, "a new club started customised")
	assert_false(draft.academy_kept_notice, "a new club started with a kept-academy notice")
	assert_eq(draft.club["academy"],
		CustomClubStature.academy_defaults(str(draft.club["stature"])),
		"a new club did not start on its stature defaults")
	_tap("pick:stature=contender")
	assert_eq(draft.club["academy"], {"facilities": 4, "coaching": 4, "mentoring": 4},
		"untouched academy grades did not follow Stature")
	assert_false(draft.academy_customized, "following Stature marked the academy customised")
	assert_false(draft.academy_kept_notice, "following Stature raised the kept-academy notice")
	assert_eq(draft.club["stadium"], stadium, "changing Stature altered the stadium")
	_tap("pick:stature=minnow")
	assert_eq(draft.club["academy"], {"facilities": 1, "coaching": 1, "mentoring": 1},
		"further Stature changes stopped syncing untouched grades")


func test_custom_academy_grades_are_kept_across_stature_changes() -> void:
	var draft := _new()
	_tap("step:3")
	_tap("pick:stature=contender")
	_tap("step:7")
	_tap("dec:academy/facilities")
	assert_eq(int(draft.club["academy"]["facilities"]), 3, "the academy grade did not step")
	assert_true(draft.academy_customized, "a Step 8 edit did not mark the academy customised")
	for id in shell.wizard.form.doors.keys():
		assert_false(str(id).contains("reset"), "a reset button appeared on Step 8")
	_tap("step:3")
	assert_false(draft.academy_kept_notice, "an edit without a Stature change raised the notice")
	assert_false(_notes().has("Custom academy grades kept — edit them on Step 8 (Academy)."),
		"kept-academy notice showed early")
	var kept: Dictionary = draft.club["academy"].duplicate(true)
	_tap("pick:stature=giant")
	assert_eq(draft.club["academy"], kept, "a customised academy was overwritten")
	assert_true(draft.academy_kept_notice, "changing Stature did not raise the kept-academy notice")
	assert_true(_notes().has("Custom academy grades kept — edit them on Step 8 (Academy)."),
		"no kept-academy notice row")
	assert_eq(_info("Academy defaults"),
		"Facilities 5/5 (Elite) · Coaching 5/5 (Elite) · Mentoring 5/5 (Elite)",
		"the defaults row did not show the selected stature defaults")
	assert_false(draft.squad_customized, "the untouched squad became customised")
	assert_false(draft.squad_kept_notice, "an untouched squad raised its kept notice")
	_tap("step:7")
	_tap("inc:academy/facilities")
	assert_eq(int(draft.club["academy"]["facilities"]), 4, "the grade did not step again")
	assert_false(draft.academy_kept_notice, "editing on Step 8 did not clear the kept notice")
	_tap("step:3")
	assert_false(_notes().has("Custom academy grades kept — edit them on Step 8 (Academy)."),
		"the kept-academy notice stayed after a Step 8 edit")


func test_clamped_academy_presses_are_not_edits() -> void:
	var draft := _new()
	_tap("step:3")
	_tap("pick:stature=minnow")
	_tap("step:7")
	_tap("dec:academy/facilities")
	assert_eq(int(draft.club["academy"]["facilities"]), 1, "the floor was not held")
	assert_false(draft.academy_customized, "a clamped low press marked the academy customised")
	_tap("step:3")
	_tap("pick:stature=giant")
	assert_eq(draft.club["academy"], {"facilities": 5, "coaching": 5, "mentoring": 5},
		"a clamped no-op blocked Stature sync")
	_tap("step:7")
	_tap("inc:academy/mentoring")
	assert_eq(int(draft.club["academy"]["mentoring"]), 5, "the ceiling was not held")
	assert_false(draft.academy_customized, "a clamped high press marked the academy customised")


func test_reopened_academy_customisation_detection_ignores_json_number_types() -> void:
	var club := CustomClubDefaults.build("Academy Reopen", "contender", "ENG", 5)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(club))
	var draft := CustomClubDraft.new(parsed, false)
	assert_false(draft.academy_customized, "a saved default academy read customised")
	assert_false(draft.academy_kept_notice, "a reopened club started with a kept notice")
	CustomClubActions.pick(draft, "stature=giant")
	assert_eq(draft.club["academy"], {"facilities": 5, "coaching": 5, "mentoring": 5},
		"a reopened default academy did not follow Stature")
	var custom: Dictionary = JSON.parse_string(JSON.stringify(club))
	(custom["academy"] as Dictionary)["coaching"] = 2
	var edited := CustomClubDraft.new(custom, false)
	assert_true(edited.academy_customized, "a saved custom academy read untouched")
	CustomClubActions.pick(edited, "stature=giant")
	assert_eq(int(edited.club["academy"]["coaching"]), 2,
		"a reopened custom academy followed Stature")
	assert_true(edited.academy_kept_notice, "a reopened custom academy raised no notice")


func test_academy_and_squad_customisation_stay_independent() -> void:
	var draft := _edit()
	draft.write("players/0/name", "Custom One")
	_tap("step:7")
	_tap("inc:academy/facilities")
	_tap("step:3")
	var stadium: Dictionary = draft.club["stadium"].duplicate(true)
	_tap("pick:stature=giant")
	assert_true(draft.squad_kept_notice, "the kept-squad notice did not raise")
	assert_true(draft.academy_kept_notice, "the kept-academy notice did not raise")
	assert_eq(draft.club["stadium"], stadium, "changing Stature altered the stadium")
	var notes := _notes()
	var squad_at := notes.find(
		"Custom squad kept — open Step 5 (Squad) to regenerate at Giant strength (85).")
	var academy_at := notes.find(
		"Custom academy grades kept — edit them on Step 8 (Academy).")
	assert_gte(squad_at, 0, "no kept-squad notice row")
	assert_gt(academy_at, squad_at, "the kept-academy notice is not after the kept-squad notice")
	var academy: Dictionary = draft.club["academy"].duplicate(true)
	_tap("step:4")
	_tap("act:regen")
	assert_eq(draft.club["academy"], academy, "REGENERATE changed the academy grades")
	assert_false(draft.squad_customized, "REGENERATE did not reset the squad flag")
	_tap("step:7")
	_tap("step:3")
	assert_false(draft.squad_kept_notice, "REGENERATE left the kept-squad notice")
	assert_true(draft.academy_kept_notice, "REGENERATE cleared the kept-academy notice")
	assert_true(draft.academy_customized, "REGENERATE cleared the academy custom flag")


func test_stature_academy_value_helper_note_and_notices_wrap_without_overlap() -> void:
	for setup in [[DESK, false], [Vector2(411, 914), true], [Vector2(913, 411), true]]:
		shell.size = setup[0] as Vector2
		shell.touch = bool(setup[1])
		var draft := _edit()
		draft.write("players/0/name", "Custom One")
		draft.write("academy/facilities", 4)
		CustomClubActions.pick(draft, "stature=giant")
		CustomClubActions.go(draft, 3)
		shell.wizard_flow.refresh()
		var form := shell.wizard.form
		var info_at := -1
		var helper_at := -1
		var squad_at := -1
		var academy_at := -1
		for i in range(form.rows.size()):
			var row: Dictionary = form.rows[i]
			var kind := str(row.get("kind", ""))
			var label := str(row.get("label", ""))
			if kind == "info" and label == "Academy defaults":
				info_at = i
			elif kind == "note" and label == AcademyGradeEffects.STATURE_NOTE:
				helper_at = i
			elif kind == "note" and label.begins_with("Custom squad kept"):
				squad_at = i
			elif kind == "note" \
					and label == "Custom academy grades kept — edit them on Step 8 (Academy).":
				academy_at = i
		assert_gte(info_at, 0, "no Academy defaults row at %s" % str(setup[0]))
		assert_eq(helper_at, info_at + 1,
			"helper note is not directly beneath defaults at %s" % str(setup[0]))
		assert_gte(squad_at, 0, "no kept-squad notice at %s" % str(setup[0]))
		assert_eq(academy_at, squad_at + 1,
			"kept-academy notice is not after kept-squad at %s" % str(setup[0]))
		var info_row: Dictionary = form.rows[info_at]
		assert_eq(str(info_row.get("value", "")),
			"Facilities 5/5 (Elite) · Coaching 5/5 (Elite) · Mentoring 5/5 (Elite)",
			"the row did not show the selected stature defaults")
		var value := (form._holders[info_at] as Control).get_node("Value") as Label
		assert_eq(value.text, str(info_row["value"]), "the info value lost text")
		assert_gte(value.size.y, _value_need(value.text, value.size.x) - 0.5,
			"Academy defaults value clipped at %s" % str(setup[0]))
		for at in [helper_at, squad_at, academy_at]:
			var holder := form._holders[at] as Control
			var note := holder.get_node("Note") as Label
			assert_gte(holder.size.y, _note_need(note.text, note.size.x) - 0.5,
				"note row is too short at %s: %s" % [str(setup[0]), note.text])
			assert_gte(note.size.y, _note_need(note.text, note.size.x) - 0.5,
				"note text is clipped at %s: %s" % [str(setup[0]), note.text])
			assert_lte(note.size.x, form.size.x + 0.5,
				"note is wider than the form at %s" % str(setup[0]))
		for at in [info_at, helper_at, squad_at, academy_at]:
			if at + 1 >= form.rows.size():
				continue
			var prev := form._holders[at] as Control
			var nxt := form._holders[at + 1] as Control
			assert_gte(float(nxt.get_meta("rest_y", 0.0)),
				float(prev.get_meta("rest_y", 0.0)) + prev.size.y - 0.5,
				"row overlap after row %d at %s" % [at, str(setup[0])])
	shell.touch = false
	shell.size = DESK


func test_opening_a_legacy_v1_club_shows_the_cleared_overrides_notice() -> void:
	var legacy := example.duplicate(true)
	legacy["version"] = 1
	legacy["finance_overrides"] = {"cash": 1234567, "revenue_base": null,
		"wage_budget": null, "reputation": null}
	var path := CustomClubStore.path_for(str(legacy["id"]))
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify(legacy))
	out.close()
	var draft := _edit()
	assert_false(draft.dirty(), "stripping legacy overrides marked the draft dirty")
	assert_true(draft.legacy_overrides_cleared, "the legacy override flag was lost")
	_tap("step:3")
	assert_true(_rows_text().contains("Saved finance overrides were cleared — set overrides "
		+ "when placing this club in a league or custom competition."), _rows_text())
	_tap("save")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_eq(int(stored["version"]), 2)
	assert_false(stored.has("finance_overrides"), "saving kept legacy finance overrides")


func test_reopened_squad_customisation_detection_ignores_json_number_types() -> void:
	var club := CustomClubDefaults.build("Generated", "established", "ENG", 5)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(club))
	var draft := CustomClubDraft.new(parsed, false)
	assert_false(draft.squad_customized, "a generated saved squad read as customised")
	(parsed["players"][0] as Dictionary)["name"] = "Hand Edited"
	assert_true(CustomClubDraft.new(parsed, false).squad_customized,
		"a hand-edited saved squad read as untouched")
	draft.write("players/0/name", "Changed")
	assert_true(draft.squad_customized, "writing a player field did not mark customised")


func test_style_and_manager_presets_sliders_and_levers() -> void:
	var draft := _edit()
	_tap("step:5")
	var squad: Array = draft.club["players"].duplicate(true)
	_tap("act:style=high_press")
	assert_eq(draft.read("tactics/style_press"), 0.85, "the style preset missed")
	_tap("next:tactics/formation")
	assert_true(Formations.is_catalogue(str(draft.read("tactics/formation"))), "bad formation")
	assert_eq(draft.club["players"], squad, "a formation change overwrote the squad")
	var bar: VolumeSlider = shell.wizard.form.sliders["tactics/style_width"]
	_reveal_row(shell.wizard.form, "tactics/style_width")
	var rect := bar.bar_rect()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	shell.handle_input(press, rect.position + Vector2(rect.size.x * 0.25, rect.size.y * 0.5))
	shell.handle_input(InputEventMouseMotion.new(), rect.position + Vector2(rect.size.x, 2.0))
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(release, rect.end)
	assert_eq(draft.read("tactics/style_width"), 1.0, "the slider drag did not land")
	_tap("step:6")
	_tap("act:manager=low_block")
	assert_eq(draft.read("manager/mentality"), "cautious", "the manager preset missed")
	_tap("pick:manager/mentality=positive")
	assert_eq(draft.read("manager/mentality"), "positive", "the mentality pick missed")
	var had: bool = draft.read("manager/levers").has("width")
	_tap("act:lever=width")
	assert_ne(draft.read("manager/levers").has("width"), had, "the lever did not flip")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))


func test_squad_step_generates_adds_edits_and_removes_players() -> void:
	var draft := _edit()
	_tap("step:4")
	var form := shell.wizard.form
	assert_false(form.doors.has("edit:squad_seed"), "the seed field stayed")
	assert_false(form.doors.has("act:shuffle"), "the shuffle button stayed")
	assert_false(form.doors.has("edit:strength"), "the free strength row stayed")
	assert_false(form.sliders.has("strength"), "the strength slider stayed")
	assert_false(form.doors.has("act:generate"), "the old GENERATE door stayed")
	assert_eq((form.doors["act:regen"] as Button).text, "REGENERATE", "wrong regenerate label")
	assert_eq((form.doors["act:add"] as Button).text, "+ ADD PLAYER", "wrong add label")
	assert_true(str(form.rows[1].get("value", "")).contains("Target 74 (Established)"),
		"the squad summary lost the target strength")
	var count: int = draft.club["players"].size()
	_tap("act:add")
	assert_eq(draft.club["players"].size(), count + 1, "ADD PLAYER did not add")
	assert_eq(draft.player, count, "the new player is not selected")
	assert_false(draft.show_subs, "a new player opened with sub-stats")
	var inspector := shell.wizard.inspector_form
	assert_true(inspector.visible, "the player inspector did not open")
	var base := "players/%d/" % count
	_tap("prev:%srole" % base)
	_tap("next:%srole" % base)
	_tap("next:%srole" % base)
	assert_eq(draft.read(base + "pos"), FCRatings.position_for(str(draft.read(base + "role"))),
		"pos did not follow role")
	var ovr := int(draft.read(base + "ovr"))
	_tap("inc:%sovr" % base)
	assert_ne(int(draft.read(base + "ovr")), 0, "ovr was wiped")
	assert_true(absi(int(draft.read(base + "ovr")) - ovr) <= 3, "target OVR jumped")
	var old_age := int(draft.read(base + "age"))
	var old_dob := str(draft.read(base + "date_of_birth"))
	_tap("dec:%sage" % base)
	assert_eq(int(draft.read(base + "age")), old_age - 1, "age did not step")
	assert_eq(str(draft.read(base + "date_of_birth")),
		CustomClubDraft.birth_for(old_age - 1, old_dob), "dob did not follow age")
	_tap("act:subs")
	assert_true(draft.show_subs, "Edit sub-stats did not switch on")
	assert_true(inspector.doors.has("inc:%ssubs/finishing" % base), "no sub-stat rows")
	_tap("act:remove")
	assert_eq(draft.club["players"].size(), count, "REMOVE did not remove")
	assert_eq(draft.player, -1, "REMOVE kept the inspector open")
	assert_false(draft.show_subs, "REMOVE kept sub-stats open")
	_tap("player:0")
	assert_eq(draft.player, 0, "a player row did not open the inspector")
	_tap("act:close")
	assert_eq(draft.player, -1, "CLOSE did not close the inspector")
	assert_false(draft.show_subs, "CLOSE kept sub-stats open")
	assert_true(draft.squad_customized, "squad edits did not mark customised")
	var old_seed := int(draft.read("squad_seed"))
	_tap("act:regen")
	assert_eq(draft.club["players"].size(), CustomClubSquad.SIZE, "REGENERATE did not make 24")
	assert_false(draft.squad_customized, "REGENERATE kept the custom flag")
	assert_ne(int(draft.read("squad_seed")), old_seed, "REGENERATE kept the old seed")
	assert_true(CustomClubSchema.whole(draft.read("squad_seed")), "REGENERATE made a bad seed")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))


func test_squad_step_pins_header_shows_scroll_thumb_and_takes_pan() -> void:
	var draft := _new()
	_tap("step:4")
	var form := shell.wizard.form
	assert_gt(form._pin_h, 0.0, "the squad header did not pin")
	assert_true(form._thumb.visible, "an overflowing squad list has no scrollbar thumb")
	var track_y := form._pin_h + 4.0
	var track_h := maxf(form.size.y - form._pin_h - 8.0, 1.0)
	var view_h := maxf(form.size.y - form._pin_h, 1.0)
	var raw_h := maxf(form._content_h - form._pin_h, view_h)
	var thumb_h := clampf(track_h * view_h / raw_h, 18.0, track_h)
	assert_almost_eq(form._thumb.size.y, thumb_h, 0.5, "the scrollbar thumb is not proportional")
	assert_almost_eq(form._thumb.position.y, track_y, 0.5, "the scrollbar thumb did not start at top")
	var regen_y: float = (form.doors["act:regen"] as Control).get_global_rect().position.y
	var player_y: float = (form.doors["player:0"] as Control).get_global_rect().position.y
	form.scroll_by(90.0)
	assert_almost_eq(form._thumb.position.y,
		track_y + (track_h - thumb_h) * (form.scroll / form.max_scroll()), 0.5,
		"the scrollbar thumb did not follow the scroll position")
	assert_almost_eq((form.doors["act:regen"] as Control).get_global_rect().position.y, regen_y,
		0.5, "the pinned header moved while scrolling")
	assert_lt((form.doors["player:0"] as Control).get_global_rect().position.y, player_y,
		"the player list did not scroll under the header")
	form.scroll = 0.0
	form.scroll_by(1.0)
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 2.0)
	shell.handle_input(pan, form.get_global_rect().get_center())
	assert_gt(form.scroll, 60.0, "the trackpad pan did not scroll the form")
	form.size.y = 300.0
	form.settle()
	assert_almost_eq(form._pin_h, 0.0, 0.01, "a short viewport kept the pinned header")
	form.scroll_by(1.0e7)
	assert_almost_eq(form.content_height - form._content_h,
		ChromeRhythm.SCROLL_END_PAD if form._content_h > form.size.y else 0.0, 0.01,
		"the squad scroll extent lost its exact trailing gap")


func test_trackpad_pan_over_the_wizard_through_match_input_scrolls_the_form() -> void:
	shell.ui_scale = 1.0
	var draft := _edit()
	_tap("step:4")
	var form := shell.wizard.form
	assert_gt(form.max_scroll(), 0.0, "the Squad roster did not overflow")
	form.scroll_by(-1.0e7)
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 2.0)
	pan.position = form.get_global_rect().get_center()
	var host := PanGame.new()
	host.menus = PanMenus.new()
	host.menus.shell = shell
	var router := MatchInput.new(host)
	assert_true(router.handle(pan), "MatchInput dropped the pan gesture")
	assert_gt(form.scroll, 60.0, "the pan gesture through MatchInput did not scroll the form")


func test_squad_filters_and_sorting_project_without_mutation() -> void:
	var draft := _edit()
	_tap("step:4")
	var form := shell.wizard.form
	var players: Array = draft.club["players"]
	var original: Array = players.duplicate(true)
	var dirty := draft.dirty()
	var customized := draft.squad_customized
	var counts := {"GK": 0, "DEF": 0, "MID": 0, "FWD": 0}
	for raw in players:
		var role := str((raw as Dictionary).get("role", ""))
		var chip := CustomClubSquadTable.chip_for_role(role)
		counts[chip] = int(counts[chip]) + 1
	for chip in ["GK", "DEF", "MID", "FWD"]:
		_tap("act:filter=" + chip)
		assert_eq(draft.squad_filter, chip, "filter chip did not select")
		assert_true((form.doors["act:filter=" + chip] as SegmentButton).chosen,
			"filter chip did not show chosen")
		var visible := CustomClubSquadTable.visible_indices(draft)
		assert_eq(visible.size(), int(counts[chip]), "filter count drifted for %s" % chip)
		for index in visible:
			assert_eq(CustomClubSquadTable.chip_for_role(
				str((players[int(index)] as Dictionary).get("role", ""))), chip,
				"a filtered player leaked through")
		var player_rows := form.rows.filter(func(r): return str((r as Dictionary).get(
			"kind", "")) == "player_row")
		assert_eq(player_rows.size(), int(counts[chip]), "player rows did not follow filter")
	_tap("act:filter=ALL")
	assert_eq(CustomClubSquadTable.visible_indices(draft), range(players.size()),
		"ALL did not restore saved order")
	assert_true((form.doors["act:filter=ALL"] as SegmentButton).chosen, "ALL chip not chosen")
	var has_arrow := false
	for raw in form.rows:
		var row: Dictionary = raw
		if str(row.get("kind", "")) == "column_header":
			for col in row.get("columns", []):
				if str((col as Dictionary).get("label", "")).contains("▲") or str(
						(col as Dictionary).get("label", "")).contains("▼"):
					has_arrow = true
	assert_false(has_arrow, "default order showed a sort arrow")
	_tap("act:sort=OVR")
	assert_eq(draft.squad_sort, "OVR", "OVR header did not sort")
	assert_true(draft.squad_desc, "OVR first click was not descending")
	assert_true((form.doors["act:sort=OVR"] as Button).text.contains("▼"), "OVR lost down arrow")
	var order := CustomClubSquadTable.visible_indices(draft)
	for i in range(order.size() - 1):
		var a: Dictionary = players[int(order[i])]
		var b: Dictionary = players[int(order[i + 1])]
		assert_gte(int(a["ovr"]), int(b["ovr"]), "OVR sort was not descending")
		if int(a["ovr"]) == int(b["ovr"]):
			assert_lt(int(order[i]), int(order[i + 1]), "OVR tie did not keep index order")
	_tap("act:sort=OVR")
	assert_false(draft.squad_desc, "OVR second click did not flip")
	assert_true((form.doors["act:sort=OVR"] as Button).text.contains("▲"), "OVR lost up arrow")
	_tap("act:sort=PLAYER")
	assert_eq(draft.squad_sort, "PLAYER", "PLAYER header did not sort")
	assert_false(draft.squad_desc, "PLAYER first click was not ascending")
	order = CustomClubSquadTable.visible_indices(draft)
	for i in range(order.size() - 1):
		var a_name := str((players[int(order[i])] as Dictionary).get("name", "")).to_lower()
		var b_name := str((players[int(order[i + 1])] as Dictionary).get("name", "")).to_lower()
		assert_true(a_name <= b_name, "PLAYER sort was not case-insensitive ascending")
	_tap("act:sort=#")
	assert_false(draft.squad_desc, "# first click was not ascending")
	order = CustomClubSquadTable.visible_indices(draft)
	for i in range(order.size() - 1):
		assert_lte(int((players[int(order[i])] as Dictionary).get("number", 0)),
			int((players[int(order[i + 1])] as Dictionary).get("number", 0)),
			"# sort was not ascending")
	_tap("act:sort=AGE")
	assert_false(draft.squad_desc, "AGE first click was not ascending")
	order = CustomClubSquadTable.visible_indices(draft)
	for i in range(order.size() - 1):
		assert_lte(int((players[int(order[i])] as Dictionary).get("age", 0)),
			int((players[int(order[i + 1])] as Dictionary).get("age", 0)),
			"AGE sort was not ascending")
	_tap("act:sort=POS")
	assert_false(draft.squad_desc, "POS first click was not ascending")
	order = CustomClubSquadTable.visible_indices(draft)
	var ranks := {"GK": 0, "DEF": 1, "MID": 2, "FWD": 3}
	var last_rank := -1
	var last_role := -1
	var cam := -1
	var rw := -1
	for i in range(order.size()):
		var role := str((players[int(order[i])] as Dictionary).get("role", ""))
		var rank := int(ranks[CustomClubSquadTable.chip_for_role(role)])
		var role_index := Formations.CANONICAL_ROLES.find(role)
		assert_gte(rank, last_rank, "POS groups sorted out of order")
		if rank == last_rank:
			assert_gte(role_index, last_role, "POS roles sorted out of order")
		last_rank = rank
		last_role = role_index
		if role == "CAM":
			cam = i
		if role == "RW":
			rw = i
	assert_gt(cam, -1, "no CAM in the sorted list")
	assert_gt(rw, -1, "no RW in the sorted list")
	assert_lt(cam, rw, "RW sorted ahead of CAM")
	var pos_label := ""
	for raw in form.rows:
		var row: Dictionary = raw
		if str(row.get("kind", "")) == "column_header":
			for col in row.get("columns", []):
				if str((col as Dictionary).get("key", "")) == "POS":
					pos_label = str((col as Dictionary).get("label", ""))
	assert_true(pos_label.contains("▲"), "active POS header lost its arrow")
	assert_eq(draft.club["players"], original, "filter/sort mutated players")
	assert_eq(draft.dirty(), dirty, "filter/sort marked the draft dirty")
	assert_eq(draft.squad_customized, customized, "filter/sort changed customised state")


func test_squad_empty_filter_shows_calm_note() -> void:
	var doc := example.duplicate(true)
	for raw in doc["players"]:
		var row: Dictionary = raw
		if CustomClubSquadTable.chip_for_role(str(row.get("role", ""))) == "FWD":
			row["role"] = "CAM"
	var draft := CustomClubDraft.new(doc, false)
	draft.squad_filter = "FWD"
	var rows := CustomClubSquadTable.rows(draft)
	var has_note := false
	for raw in rows:
		var row: Dictionary = raw
		assert_ne(str(row.get("kind", "")), "player_row", "empty filter kept player rows")
		if str(row.get("kind", "")) == "note" and str(row.get("label", "")) \
				== "No FWD players in this squad.":
			has_note = true
	assert_true(has_note, "empty filter showed no calm note")


func test_squad_regenerate_rolls_fresh_seed_and_keeps_filter_sort() -> void:
	var draft := _new()
	_tap("step:4")
	_tap("act:filter=MID")
	_tap("act:sort=AGE")
	var desc := draft.squad_desc
	var stature := str(draft.club.get("stature", ""))
	var formation := str(draft.read("tactics/formation"))
	var nation := str(draft.read("identity/nation"))
	var last_seed := int(draft.read("squad_seed"))
	for i in range(3):
		_tap("act:regen")
		var seed_value: Variant = draft.read("squad_seed")
		assert_true(CustomClubSchema.whole(seed_value), "seed is not a whole number")
		assert_gte(int(seed_value), 0, "seed below range")
		assert_lte(int(seed_value), 99999, "seed above range")
		assert_ne(int(seed_value), last_seed, "REGENERATE kept the previous seed")
		last_seed = int(seed_value)
		assert_eq(draft.club["players"], CustomClubSquad.generate(
			CustomClubStature.strength(stature), nation, formation, last_seed),
			"REGENERATE did not rebuild at stature strength")
		assert_eq(draft.club["players"].size(), CustomClubSquad.SIZE, "REGENERATE lost 24 players")
		assert_false(draft.squad_customized, "REGENERATE kept customized")
		assert_false(draft.squad_kept_notice, "REGENERATE kept the kept-squad notice")
		assert_eq(draft.player, -1, "REGENERATE kept selection")
		assert_false(draft.show_subs, "REGENERATE kept sub-stats open")
		assert_eq(draft.squad_filter, "MID", "REGENERATE lost the filter")
		assert_eq(draft.squad_sort, "AGE", "REGENERATE lost the sort")
		assert_eq(draft.squad_desc, desc, "REGENERATE lost the sort direction")
		assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(draft.club))
	var reopened := CustomClubDraft.new(parsed, false)
	assert_false(reopened.squad_customized, "reopened generated squad read customised")
	assert_eq(int(reopened.read("squad_seed")), last_seed, "saved JSON lost the seed")
	assert_true(CustomClubSchema.whole(reopened.read("squad_seed")), "saved seed is not whole")


func _chip_at(draft: CustomClubDraft, index: int) -> String:
	return CustomClubSquadTable.chip_for_role(
		str((draft.club["players"][index] as Dictionary).get("role", "")))


func test_squad_add_clears_hiding_filter_reveals_player_and_hides_at_cap() -> void:
	var draft := _edit()
	_tap("step:4")
	var form := shell.wizard.form
	while draft.club["players"].size() > CustomClubPlayers.MIN_PLAYERS:
		draft.remove_player(0)
	shell.wizard_flow.refresh()
	_tap("act:filter=GK")
	_tap("act:add")
	var index: int = draft.club["players"].size() - 1
	var first_chip := _chip_at(draft, index)
	assert_eq(draft.player, index, "new player was not selected")
	assert_eq(draft.squad_filter, "GK" if first_chip == "GK" else "ALL",
		"a hiding filter was not cleared")
	assert_false(draft.show_subs, "a new player opened sub-stats")
	assert_true(draft.squad_customized, "ADD PLAYER did not mark customized")
	var row_rect: Rect2 = (form.doors["player:%d" % index] as Control).get_global_rect()
	assert_true(form._scroll_clip.get_global_rect().encloses(row_rect),
		"new player row stayed offscreen")
	var insp := shell.wizard.inspector_form
	assert_true(insp.visible, "new player did not open the inspector")
	var name_field := insp.doors.get("edit:players/%d/name" % index, null) as Control
	assert_not_null(name_field, "new player name field is missing from the inspector")
	assert_true(insp._scroll_clip.get_global_rect().encloses(name_field.get_global_rect()),
		"new player editor field stayed offscreen in the inspector")
	_tap("act:sort=OVR")
	assert_eq(draft.squad_sort, "OVR", "sort header did not apply before adding")
	var cleared := false
	for _attempt in range(12):
		var probe: String = str(["GK", "DEF", "MID", "FWD"][_attempt % 4])
		_tap("act:filter=" + probe)
		_tap("act:add")
		var second_index: int = draft.club["players"].size() - 1
		assert_eq(draft.squad_sort, "OVR", "adding reset the active sort")
		assert_eq(draft.player, second_index, "new player was not selected under sort")
		assert_true(form._scroll_clip.get_global_rect().encloses(
			(form.doors["player:%d" % second_index] as Control).get_global_rect()),
			"new row was not revealed under the active sort")
		if _chip_at(draft, second_index) != probe:
			assert_eq(draft.squad_filter, "ALL", "a hiding filter was not cleared under sort")
			cleared = true
			break
		assert_eq(draft.squad_filter, probe, "a visible filter was not kept")
	assert_true(cleared, "generation never rolled off the probe filter")
	while draft.club["players"].size() > CustomClubPlayers.MIN_PLAYERS:
		draft.remove_player(0)
	shell.wizard_flow.refresh()
	for _attempt in range(6):
		var probe: String = str(["GK", "DEF", "MID", "FWD"][_attempt % 4])
		_tap("act:filter=" + probe)
		_tap("act:add")
		var index2: int = draft.club["players"].size() - 1
		var chip := _chip_at(draft, index2)
		assert_eq(draft.squad_filter, "ALL" if chip != probe else probe,
			"filter clearing disagreed with the new role")
		assert_eq(draft.player, index2, "new player was not selected")
	var notice := _row_label(form.rows, "Custom edits active — REGENERATE replaces all 24 players at Established strength (74).")
	assert_false(notice.is_empty(), "the updated custom-edits notice is missing")
	while draft.club["players"].size() < CustomClubPlayers.MAX_PLAYERS:
		draft.add_player()
	shell.wizard_flow.refresh()
	assert_false(form.doors.has("act:add"), "ADD PLAYER stayed visible at 35")
	assert_true(form.doors.has("act:regen"), "REGENERATE vanished at 35")
	var has_add := false
	for raw in form.rows:
		var row: Dictionary = raw
		if str(row.get("kind", "")) == "actions_row":
			for spec in row.get("options", []):
				if str((spec as Dictionary).get("label", "")) == "+ ADD PLAYER":
					has_add = true
	assert_false(has_add, "ADD PLAYER stayed in the toolbar at 35")


func test_scrollbar_hides_when_content_fits() -> void:
	var form := CustomClubForm.new()
	add_child(form)
	form.size = Vector2(360, 600)
	form.show_rows([CustomWizardRows.head("ONE")])
	form.settle()
	assert_eq(form.max_scroll(), 0.0, "a fitting form still overflowed")
	assert_false(form._thumb.visible, "a fitting form showed a scrollbar thumb")
	form.queue_free()


func test_phone_add_player_opens_the_new_player_inspector_at_the_top() -> void:
	shell.touch = true
	shell.size = Vector2(411, 914)
	shell.nav.relayout()
	var draft := _edit()
	CustomClubActions.go(draft, 4)
	shell.wizard_flow.refresh()
	_tap("act:add")
	var index: int = draft.club["players"].size() - 1
	var wizard := shell.wizard
	assert_eq(draft.player, index, "phone add did not select the new player")
	assert_true(wizard.inspector_form.visible, "phone add did not open the inspector sub-view")
	assert_false(wizard.form.visible, "phone roster stayed over the inspector")
	var door := wizard.inspector_form.doors.get("edit:players/%d/name" % index, null) as Control
	assert_not_null(door, "new player name field is missing on phone")
	assert_true(wizard.inspector_form._scroll_clip.get_global_rect().encloses(door.get_global_rect()),
		"new player editor field is offscreen on phone")
	_tap("act:close")
	assert_true(wizard.form.visible, "closing the phone inspector did not return to the roster")


func test_desktop_squad_master_detail_layout_and_overview() -> void:
	var draft := _edit()
	_tap("step:4")
	var wizard := shell.wizard
	assert_true(wizard.wide_layout(), "desk did not use wide layout")
	assert_true(wizard._pane.visible, "pane hidden on the desktop squad step")
	assert_false(wizard._pane.crest.visible, "crest preview stayed on the squad step")
	assert_false(wizard._pane.home.visible, "home kit preview stayed on the squad step")
	assert_false(wizard._pane.keeper.visible, "keeper kit preview stayed on the squad step")
	assert_false(wizard._pane.status.visible, "preview status stayed on the squad step")
	assert_false((wizard._pane.get_node("HomeCap") as Control).visible, "home caption stayed")
	assert_false((wizard._pane.get_node("KeeperCap") as Control).visible, "keeper caption stayed")
	assert_true(wizard.form.visible, "roster form hidden")
	assert_true(wizard.inspector_form.visible, "inspector form hidden")
	var sheet := wizard._sheet.get_global_rect()
	var pane := wizard._pane.get_global_rect()
	var insp := wizard.inspector_form.get_global_rect()
	var form := wizard.form.get_global_rect()
	assert_almost_eq(pane.size.x, 460.0, 0.5, "1600 pane width")
	assert_almost_eq(sheet.size.x, 860.0, 0.5, "1600 sheet width")
	assert_almost_eq(pane.position.x - sheet.end.x, 16.0, 0.5, "pane gap")
	assert_almost_eq(sheet.position.x - 24.0, 1576.0 - pane.end.x, 0.5, "pair not centered")
	assert_almost_eq(sheet.position.y, pane.position.y, 0.5, "top misalign")
	assert_almost_eq(sheet.end.y, pane.end.y, 0.5, "bottom misalign")
	assert_almost_eq(form.position.x - sheet.position.x, 12.0, 0.5, "form inset")
	assert_almost_eq(insp.position.x - pane.position.x, 12.0, 0.5, "inspector left inset")
	assert_almost_eq(pane.end.x - insp.end.x, 12.0, 0.5, "inspector right inset")
	assert_almost_eq(insp.position.y - pane.position.y, 12.0, 0.5, "inspector top inset")
	assert_almost_eq(pane.end.y - insp.end.y, 12.0, 0.5, "inspector bottom inset")
	assert_eq(UiRobotAudit.check_wizard_band_clearance("custom-club-editor", wizard).size(), 0,
		"band clearance audit failed")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Status").get("value", "")),
		"OK — ready to save", "overview status wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Squad").get("value", "")),
		"24 players (18–35)", "overview squad size wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Strength").get("value", "")),
		"Avg %d / Target 74" % CustomClubPlayers.average_ovr(draft.club), "overview strength wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "GK").get("value", "")), "3 (min 2)",
		"overview GK wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "DEF").get("value", "")), "9", "overview DEF wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "MID").get("value", "")), "6", "overview MID wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "FWD").get("value", "")), "6", "overview FWD wrong")
	assert_false(_row_label(wizard.inspector_form.rows, "Select a player to inspect or edit.").is_empty(),
		"overview prompt missing")
	var row_door := wizard.form.doors["player:0"] as CustomClubSquadRow
	shell.handle_input(InputEventMouseMotion.new(), row_door.get_global_rect().get_center())
	assert_true(row_door.hover, "hover did not reach the player row")
	shell.handle_input(InputEventMouseMotion.new(), Vector2(1.0, 1.0))
	assert_false(row_door.hover, "hover stayed after leaving the row")
	_tap("player:0")
	assert_eq(draft.player, 0, "player row did not select")
	var head: Dictionary = wizard.inspector_form.rows[0]
	assert_eq(str(head.get("kind", "")), "inspector_bar", "no pinned inspector head")
	assert_eq(str(head.get("title", "")), "#1 D. Brooks", "inspector head title wrong")
	assert_eq((wizard.inspector_form.doors["act:close"] as Button).text, "CLOSE", "close label wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Name").get("value", "")), "D. Brooks", "name row wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Role").get("value", "")), "GK", "role row wrong")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Nation").get("value", "")),
		MarketNationalities.label(str(draft.text_of("players/0/nationality"))), "nation row wrong")
	assert_false((wizard.inspector_form.doors["act:remove"] as Button).disabled,
		"remove disabled at 24 players")
	_tap("player:0")
	assert_eq(draft.player, -1, "clicking the selected row did not close the inspector")
	assert_true(_row_label(wizard.inspector_form.rows, "Squad").get("value", "") != "",
		"overview did not return")
	_tap("player:0")
	_tap("next:players/0/role")
	assert_eq(draft.player, 0, "role edit closed the inspector")
	assert_eq(str(wizard.inspector_form.rows[0].get("kind", "")), "inspector_bar",
		"role edit lost the inspector")
	shell.size = Vector2(960, 900)
	shell.nav.relayout()
	sheet = wizard._sheet.get_global_rect()
	pane = wizard._pane.get_global_rect()
	assert_almost_eq(pane.size.x, 360.0, 0.5, "960 pane width")
	assert_almost_eq(sheet.size.x, 536.0, 0.5, "960 sheet width")
	assert_almost_eq(pane.position.x - sheet.end.x, 16.0, 0.5, "960 pane gap")
	assert_almost_eq(sheet.position.x, 24.0, 0.5, "960 left margin")
	assert_almost_eq(pane.end.x, 936.0, 0.5, "960 right margin")
	assert_eq(UiRobotAudit.check_wizard_band_clearance("custom-club-editor", wizard).size(), 0,
		"960 band clearance audit failed")
	_tap("act:close")
	draft.write("players/0/number", 0)
	shell.wizard_flow.refresh()
	var error_count: int = draft.check()["errors"].size()
	assert_gt(error_count, 0, "invalid shirt number passed")
	assert_eq(str(_row_label(wizard.inspector_form.rows, "Status").get("value", "")),
		"%d to fix before saving" % error_count, "overview status missed errors")


func test_desktop_inspector_scroll_routing_and_substat_toggle() -> void:
	shell.size = Vector2(1600, 600)
	shell.nav.relayout()
	var draft := _edit()
	_tap("step:4")
	var wizard := shell.wizard
	assert_true(wizard.wide_layout(), "short desk did not use wide layout")
	var form := wizard.form
	var insp := wizard.inspector_form
	form.scroll_by(140.0)
	var kept := form.scroll
	assert_gt(kept, 0.0, "roster did not overflow")
	shell.wizard_flow.press("player:12")
	assert_eq(draft.player, 12, "player action did not select")
	assert_almost_eq(form.scroll, kept, 0.5, "selection changed roster scroll")
	assert_almost_eq(insp.scroll, 0.0, 0.01, "selection did not reset inspector scroll")
	assert_gt(insp.max_scroll(), 0.0, "inspector did not overflow")
	var insp_center := insp.get_global_rect().get_center()
	var form_center := form.get_global_rect().get_center()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	form.scroll_by(-1.0e7)
	insp.scroll_by(-1.0e7)
	var form_before := form.scroll
	shell.handle_input(wheel, insp_center)
	assert_gt(insp.scroll, 0.0, "wheel over inspector did not scroll it")
	assert_almost_eq(form.scroll, form_before, 0.01, "wheel over inspector moved roster")
	shell.wizard_flow.pointer.scroll_form = insp
	insp.scroll_by(-1.0e7)
	_key(KEY_DOWN)
	assert_gt(insp.scroll, 0.0, "Down did not scroll the inspector")
	_key(KEY_UP)
	insp.scroll_by(-1.0e7)
	var insp_before := insp.scroll
	shell.handle_input(wheel, form_center)
	assert_almost_eq(insp.scroll, insp_before, 0.01, "wheel over roster moved inspector")
	assert_gt(form.scroll, form_before, "wheel over roster did not scroll it")
	form.scroll_by(-1.0e7)
	insp.scroll_by(-1.0e7)
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 2.0)
	shell.handle_input(pan, insp_center)
	assert_gt(insp.scroll, 0.0, "pan over inspector did not scroll it")
	assert_almost_eq(form.scroll, 0.0, 0.01, "pan over inspector moved roster")
	insp_before = insp.scroll
	shell.handle_input(pan, form_center)
	assert_gt(form.scroll, 0.0, "pan over roster did not scroll it")
	assert_almost_eq(insp.scroll, insp_before, 0.01, "pan over roster moved inspector")
	form.scroll_by(-1.0e7)
	insp.scroll_by(-1.0e7)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	var motion := InputEventMouseMotion.new()
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(press, insp_center)
	shell.handle_input(motion, insp_center - Vector2(0.0, 50.0))
	shell.handle_input(release, insp_center - Vector2(0.0, 50.0))
	assert_gt(insp.scroll, 0.0, "drag over inspector did not scroll it")
	assert_almost_eq(form.scroll, 0.0, 0.01, "drag over inspector moved roster")
	form.scroll_by(-1.0e7)
	insp.scroll_by(-1.0e7)
	shell.handle_input(press, form_center)
	shell.handle_input(motion, form_center - Vector2(0.0, 50.0))
	shell.handle_input(release, form_center - Vector2(0.0, 50.0))
	assert_gt(form.scroll, 0.0, "drag over roster did not scroll it")
	assert_almost_eq(insp.scroll, 0.0, 0.01, "drag over roster moved inspector")
	form.scroll_by(-1.0e7)
	insp.scroll_by(-1.0e7)
	insp.scroll_by(80.0)
	var toggled := insp.scroll
	assert_gt(toggled, 0.0, "inspector did not scroll before toggle")
	shell.wizard_flow.press("act:subs")
	assert_true(draft.show_subs, "sub-stats did not open")
	assert_almost_eq(insp.scroll, clampf(toggled, 0.0, insp.max_scroll()), 0.01,
		"opening sub-stats reset inspector scroll")
	shell.wizard_flow.press("act:subs")
	assert_false(draft.show_subs, "sub-stats did not close")
	assert_almost_eq(insp.scroll, clampf(toggled, 0.0, insp.max_scroll()), 0.01,
		"closing sub-stats reset inspector scroll")


func test_mobile_squad_subview_restores_scroll_and_escape_closes() -> void:
	shell.touch = true
	shell.size = Vector2(411, 914)
	shell.nav.relayout()
	var draft := _edit()
	CustomClubActions.go(draft, 4)
	shell.wizard_flow.refresh()
	var wizard := shell.wizard
	assert_false(wizard.wide_layout(), "phone used wide layout")
	assert_false(wizard._pane.visible, "phone showed the preview pane")
	assert_true(wizard.form.visible, "phone roster hidden while idle")
	assert_false(wizard.inspector_form.visible, "phone inspector shown while idle")
	wizard.form.scroll_by(120.0)
	var saved := wizard.form.scroll
	assert_gt(saved, 0.0, "phone roster did not scroll")
	var target_id := ""
	for entry in wizard.all_doors():
		if str(entry["id"]).begins_with("player:"):
			target_id = str(entry["id"])
			break
	assert_ne(target_id, "", "no player row visible on the phone")
	_tap(target_id)
	var selected := int(target_id.substr(7))
	assert_eq(draft.player, selected, "phone player row did not open")
	assert_false(wizard.form.visible, "roster stayed over the inspector sub-view")
	assert_true(wizard.inspector_form.visible, "inspector sub-view did not open")
	assert_almost_eq(wizard.inspector_form.scroll, 0.0, 0.01, "inspector did not start at top")
	var head: Dictionary = wizard.inspector_form.rows[0]
	assert_eq(str(head.get("kind", "")), "inspector_bar", "no pinned mobile head")
	assert_eq(str(head.get("label", "")), "‹ BACK TO SQUAD", "wrong mobile back label")
	assert_eq((wizard.inspector_form.doors["act:close"] as Button).text, "‹ BACK TO SQUAD",
		"wrong mobile back text")
	_key(KEY_ESCAPE)
	assert_eq(draft.player, -1, "Esc did not leave the inspector")
	assert_true(wizard.form.visible, "Esc did not return to the roster")
	assert_false(wizard.inspector_form.visible, "Esc kept the inspector open")
	assert_almost_eq(wizard.form.scroll, clampf(saved, 0.0, wizard.form.max_scroll()), 0.5,
		"returning lost the roster scroll")
	for entry in wizard.all_doors():
		if str(entry["id"]).begins_with("player:"):
			target_id = str(entry["id"])
			break
	_tap(target_id)
	shell.wizard_flow.press("act:subs")
	_key(KEY_DOWN)
	assert_gt(wizard.inspector_form.scroll, 0.0, "Down did not scroll the phone inspector")
	_tap("act:close")
	assert_eq(draft.player, -1, "BACK TO SQUAD did not close")
	assert_false(draft.show_subs, "BACK TO SQUAD kept sub-stats open")
	assert_true(wizard.form.visible, "BACK TO SQUAD did not return to the roster")
	_tap(target_id)
	var field := "edit:players/%d/name" % int(target_id.substr(7))
	var shown: Array = []
	SoftKeyboard.on_show = func(text: String, frame: Rect2, max_length: int) -> void:
		shown.append([text, frame, max_length])
	_tap(field)
	assert_eq(draft.focus, field.substr(5), "phone inspector field did not focus")
	assert_true(not shown.is_empty(), "SoftKeyboard did not resolve the inspector field")
	assert_gt((shown[0][1] as Rect2).size.x, 0.0, "SoftKeyboard frame had no width")
	_key(KEY_ESCAPE)
	assert_eq(draft.focus, "", "Esc did not blur the inspector field")
	assert_eq(draft.player, int(target_id.substr(7)), "Esc blurred but also closed the inspector")
	_key(KEY_ESCAPE)
	assert_eq(draft.player, -1, "second Esc did not close the inspector")
	SoftKeyboard.on_show = Callable()


func test_squad_inspector_nation_picker_shows_full_name_and_code() -> void:
	assert_eq(MarketNationalities.label("BIH"), "Bosnia and Herzegovina (BIH)", "code label wrong")
	assert_eq(MarketNationalities.label("england"), "England (ENG)", "case label wrong")
	assert_eq(MarketNationalities.label(""), "Stateless", "blank label wrong")
	assert_eq(MarketNationalities.label("Stateless"), "Stateless", "stateless label wrong")
	assert_eq(MarketNationalities.label("Atlantis"), "Atlantis", "unknown label wrong")
	assert_eq(MarketNationalities.label("  Atlantis "), "Atlantis", "trimmed label wrong")
	var draft := _edit()
	_tap("step:4")
	_tap("player:0")
	var insp := shell.wizard.inspector_form
	var path := "players/0/nationality"
	var raw := str(draft.text_of(path))
	var row := _row_label(insp.rows, "Nation")
	assert_eq(str(row.get("kind", "")), "nation", "Nation row is not a picker trigger")
	assert_eq(str(row.get("text", "")), MarketNationalities.label(raw), "Nation lost its label")
	assert_eq(str(row.get("flag", "")), MarketNationalities.code_of(raw), "Nation lost its flag code")
	assert_true(MarketNationalities.known(raw), "example player nation is unknown")
	_tap("nation:" + path)
	assert_eq(draft.nation_open, path, "the nation trigger did not open the picker")
	var picker := shell.wizard.nation_picker
	assert_eq(picker.matched.size(), 170, "player picker did not list all 170 rows")
	var ids := _matched_ids(picker)
	assert_eq(ids[0], "Afghanistan", "player picker does not start at Afghanistan")
	assert_eq(ids[ids.size() - 1], "Zimbabwe", "player picker does not end at Zimbabwe")
	assert_eq(ids.find("Stateless"), ids.find("St Lucia") + 1, "Stateless left its place")
	assert_eq(ids.find("Sudan"), ids.find("Stateless") + 1, "Sudan left its place")
	var trigger := insp.doors["nation:" + path] as FloorSelect
	assert_true(trigger != null and trigger.opened, "the open picker did not light the trigger")
	assert_true(trigger.label_text().ends_with("(%s)" % MarketNationalities.code_of(raw)),
		"trigger lost its code")
	assert_not_null(trigger.flag, "trigger lost its flag")
	_key(KEY_ESCAPE)
	assert_eq(draft.nation_open, "", "Esc did not close the picker")
	assert_eq(draft.player, 0, "Esc closed the player inspector as well")
	_tap("nation:" + path)
	_type("stateless")
	_tap("nation:pick:Stateless")
	assert_eq(str(draft.read(path)), "Stateless", "Stateless did not store its full name")
	assert_eq(draft.player, 0, "choosing a player nation closed the inspector")
	shell.wizard_flow.refresh()
	trigger = insp.doors["nation:" + path] as FloorSelect
	assert_eq(trigger.label_text(), "Stateless", "Stateless trigger label wrong")
	assert_eq(trigger.flag, null, "Stateless trigger painted a flag")
	assert_false(trigger.opened, "closed trigger stayed lit")


func test_squad_remove_disabled_at_min_players() -> void:
	var draft := _edit()
	_tap("step:4")
	while draft.club["players"].size() > CustomClubPlayers.MIN_PLAYERS + 1:
		draft.remove_player(0)
	shell.wizard_flow.refresh()
	_tap("player:0")
	var insp := shell.wizard.inspector_form
	var remove_door := insp.doors["act:remove"] as Button
	assert_false(remove_door.disabled, "REMOVE disabled above 18 players")
	shell.click(remove_door.get_global_rect().get_center())
	assert_eq(draft.club["players"].size(), CustomClubPlayers.MIN_PLAYERS, "REMOVE failed above 18")
	assert_eq(draft.player, -1, "REMOVE kept the inspector open")
	shell.wizard_flow.refresh()
	_tap("player:0")
	remove_door = insp.doors["act:remove"] as Button
	assert_true(remove_door.disabled, "REMOVE stayed enabled at 18")
	assert_false(_row_label(insp.rows, "Minimum 18 players").is_empty(), "no minimum note at 18")
	shell.click(remove_door.get_global_rect().get_center())
	assert_eq(draft.club["players"].size(), CustomClubPlayers.MIN_PLAYERS,
		"disabled REMOVE removed a player")


func test_squad_wide_resize_transitions_between_two_pane_and_mobile() -> void:
	var draft := _edit()
	_tap("step:4")
	var wizard := shell.wizard
	_tap("player:0")
	assert_eq(draft.player, 0, "desktop player select failed")
	assert_true(wizard.form.visible, "desktop roster hidden after selecting")
	assert_true(wizard.inspector_form.visible, "desktop inspector hidden after selecting")
	shell.size = Vector2(411, 914)
	shell.touch = true
	shell.nav.relayout()
	assert_false(wizard.wide_layout(), "resize to phone kept wide layout")
	assert_false(wizard._pane.visible, "resize to phone kept the pane")
	assert_false(wizard.form.visible, "resize to phone kept the roster over the inspector")
	assert_true(wizard.inspector_form.visible, "resize to phone hid the inspector")
	assert_eq(draft.player, 0, "resize lost the selected player")
	assert_eq((wizard.inspector_form.doors["act:close"] as Button).text, "‹ BACK TO SQUAD",
		"resize kept the desktop close label")
	shell.size = DESK
	shell.touch = false
	shell.nav.relayout()
	assert_true(wizard.wide_layout(), "resize back to desk lost wide layout")
	assert_true(wizard._pane.visible, "resize back to desk hid the pane")
	assert_true(wizard.form.visible, "resize back to desk hid the roster")
	assert_true(wizard.inspector_form.visible, "resize back to desk hid the inspector")
	assert_eq(draft.player, 0, "resize back lost the selected player")
	assert_eq((wizard.inspector_form.doors["act:close"] as Button).text, "CLOSE",
		"resize back kept the mobile back label")


func test_review_saves_and_leaving_dirty_asks_to_discard() -> void:
	var draft := _edit()
	_tap("step:8")
	assert_false(shell.wizard.form.doors.has("save"), "the review kept the duplicate SAVE CLUB")
	assert_false(shell.wizard._next.visible, "the review footer is still visible")
	assert_eq(shell.wizard._next.text, "NEXT STEP  ›", "the hidden review footer was relabelled")
	var next_hit := shell.wizard.button_at(shell.wizard._next.get_global_rect().get_center())
	assert_ne(next_hit, "next", "the hidden review footer still hit as next")
	assert_ne(next_hit, "save_foot", "the hidden review footer still hit as save_foot")
	draft.write("identity/nickname", "The Woods")
	_key(KEY_ESCAPE)
	assert_eq(shell.screen, AppShell.SCREEN_CONFIRM, "a dirty leave did not ask")
	assert_eq(shell.confirm.title, "DISCARD CHANGES?", "wrong confirm")
	shell.confirm.press("cancel")
	assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT, "cancel left the wizard")
	assert_eq(draft.read("identity/nickname"), "The Woods", "cancel lost the edit")
	_tap("save")
	assert_false(draft.dirty(), "save left the draft dirty")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "save did not return to the list")
	var stored := CustomClubStore.read(str(example["id"]))
	assert_eq(stored["club"]["identity"]["nickname"], "The Woods", "save did not write")
	draft = _edit()
	draft.write("identity/city", "Elsewhere")
	_tap("back")
	shell.confirm.press("confirm")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "discard did not return to the list")
	stored = CustomClubStore.read(str(example["id"]))
	assert_eq(stored["club"]["identity"]["city"], example["identity"]["city"], "discard wrote")


func test_every_step_keeps_doors_tappable_on_phones() -> void:
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		var draft := _edit()
		assert_false(shell.wizard.wide_layout(), "a phone used two panes")
		for step in range(9):
			CustomClubActions.go(draft, step)
			if step == 4:
				draft.player = 0
			shell.wizard_flow.refresh()
			var rail_end := shell.wizard._rail_box.get_global_rect().end.y
			var foot_top := minf(shell.wizard._prev.get_global_rect().position.y,
				shell.wizard._next.get_global_rect().position.y)
			var room := foot_top - 12.0 - (rail_end + 12.0)
			var strip_fits: bool = room - shell.wizard.strip_h - 12.0 >= CustomClubWizard.SHEET_MIN_H
			assert_eq(shell.wizard._pane.visible, step <= 1 and strip_fits,
				"preview strip at step %d" % step)
			for entry in shell.wizard.all_doors():
				var r: Rect2 = (entry["node"] as Control).get_global_rect()
				var where := "%s step %d at %s" % [entry["id"], step + 1, vp]
				assert_gte(r.size.y, SegmentButton.HEIGHT - 0.5, "%s is under the tap floor" % where)
				assert_gte(r.position.x, -0.5, "%s starts off-screen" % where)
				assert_lte(r.end.x, vp.x + 0.5, "%s runs off the right" % where)
		CustomClubActions.go(draft, 4)
		draft.player = -1
		shell.wizard_flow.refresh()
		var mid := shell.wizard.form.get_global_rect().get_center()
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		shell.handle_input(wheel, mid)
		assert_gt(shell.wizard.form.scroll, 0.0, "the wheel did not scroll the squad")
		draft.player = 0
		shell.wizard_flow.refresh()
		_tap("edit:players/0/name")
		assert_eq(draft.focus, "players/0/name", "a phone tap did not focus")
		draft.focus = ""
		shell.wizard_flow.refresh()
		shell.wizard_flow.press("back")


func test_draft_helpers_guard_bad_paths_and_squad_bounds() -> void:
	var draft := CustomClubDraft.new(example, false)
	assert_eq(draft.read("identity/missing/deeper"), null, "a bad path read a value")
	assert_eq(draft.read("finance_overrides/cash"), null, "the example kept finance overrides")
	assert_eq(draft.text_of("identity/nickname"), "The Pines", "text_of missed a value")
	draft.write("nope/deeper", 1)
	assert_false(draft.club.has("nope"), "a bad path wrote")
	assert_eq(CustomClubDraft.birth_for(20, "2001-12-31"), "2005-12-31", "birthday after reference")
	assert_eq(CustomClubDraft.birth_for(20, ""), "2006-01-01", "blank dob default")
	while draft.club["players"].size() > CustomClubPlayers.MIN_PLAYERS:
		draft.remove_player(0)
	draft.remove_player(0)
	assert_eq(draft.club["players"].size(), CustomClubPlayers.MIN_PLAYERS, "removed below the floor")
	while draft.club["players"].size() < CustomClubPlayers.MAX_PLAYERS:
		draft.add_player()
	draft.add_player()
	assert_eq(draft.club["players"].size(), CustomClubPlayers.MAX_PLAYERS, "added past the cap")
	assert_false(draft.type_text("a"), "typing without focus was taken")
	assert_false(draft.backspace(), "backspace without focus was taken")
	draft.focus = "identity/name"
	assert_false(draft.type_text("x".repeat(CustomClubDraft.MAX_TEXT)), "the text cap was ignored")
	assert_false(CustomClubActions.apply(draft, [], "nonsense"), "a bad id applied")
	assert_false(CustomClubActions.apply(draft, [], "act:nonsense"), "a bad act applied")
	CustomClubActions.apply(draft, [], "act:filter=NOPE")
	assert_eq(draft.squad_filter, "ALL", "a bad filter applied")
	CustomClubActions.apply(draft, [], "act:sort=NOPE")
	assert_eq(draft.squad_sort, "", "a bad sort applied")
	CustomClubActions.pick(draft, "no-equals")
	CustomClubActions.bump(draft, {}, 1)
	CustomClubActions.track(draft, {}, 0.5)
	CustomClubActions.cycle(draft, {"path": "identity/nation", "choices": []}, 1)
	assert_eq(draft.read("identity/nation"), example["identity"]["nation"], "a no-op changed data")


func test_kit_preview_shapes_and_trim() -> void:
	var box := Vector2(60, 70)
	assert_eq(CustomClubKit.top(box).size(), 10, "the shirt outline drifted")
	assert_eq(CustomClubKit.bottom(box).size(), 7, "the shorts outline drifted")
	var kit := CustomClubKit.new()
	kit.size = box
	kit.show_kit(Color("#c8102e"), Color("#c8102e"), "stripes")
	assert_ne(kit.trim, kit.shirt, "a clashing trim was kept")
	assert_gt(kit.get_child_count(), 3, "the kit drew no pieces")
	kit.free()


func test_sheet_clears_bands_and_insets_on_wide_and_narrow_layouts() -> void:
	shell.ui_scale = 1.0
	shell.touch = false
	for vp in [Vector2(1600, 900), Vector2(960, 900)]:
		shell.size = vp
		_edit()
		_assert_wizard_layout(shell.wizard, shell.design_vp(), true)
		if vp.x >= 1600.0:
			assert_almost_eq(shell.wizard._sheet.size.x, 704.0, 0.5, "1600 sheet width")
			assert_almost_eq(shell.wizard.form.size.x, 680.0, 0.5, "1600 form width")
			var sheet_y: float = shell.wizard._sheet.position.y
			shell.wizard._sheet.position.y = shell.wizard._rail_box.get_global_rect().end.y
			assert_gt(UiRobotAudit.check_wizard_band_clearance(
				"custom-club-editor", shell.wizard).size(), 0, "audit missed a flush sheet")
			shell.wizard._sheet.position.y = sheet_y
		shell.wizard_flow.discard()
	shell.touch = true
	for vp in PHONES + [Vector2(800, 900)]:
		shell.size = vp
		var draft := _edit()
		for step in [0, 1, 2, 8]:
			CustomClubActions.go(draft, step)
			shell.wizard_flow.refresh()
			_assert_wizard_layout(shell.wizard, shell.design_vp(), false)
		shell.wizard_flow.discard()


func test_the_classic_editor_split_and_single_column_rows() -> void:
	shell.ui_scale = 1.0
	shell.touch = false
	for entry in [[DESK, true, 704.0, 680.0], [Vector2(960, 900), true, 588.0, 564.0],
			[Vector2(913, 411), false, 696.0, 680.0]]:
		var vp: Vector2 = entry[0]
		var wide: bool = bool(entry[1])
		shell.size = vp
		shell.touch = vp.y < 620.0
		_edit()
		var wizard := shell.wizard
		assert_eq(wizard.wide_layout(), wide, "the 960 breakpoint drifted at %s" % vp)
		assert_almost_eq(wizard._sheet.size.x, float(entry[2]), 0.5,
			"the sheet width drifted at %s" % vp)
		if wide:
			assert_almost_eq(wizard._pane.size.x, CustomClubWizardLayout.PANE_W, 0.5,
				"the preview pane lost its 300-unit width at %s" % vp)
			assert_almost_eq(wizard._pane.get_global_rect().end.x, vp.x - 24.0, 0.5,
				"the preview pane left the right margin at %s" % vp)
			assert_almost_eq(wizard.form.size.x, float(entry[3]), 0.5,
				"the form lost its classic width at %s" % vp)
		shell.wizard_flow.discard()
	shell.touch = false
	shell.size = DESK
	_edit()
	_tap("step:2")
	var form := shell.wizard.form
	var first := _row_index(form, "stadium/name")
	var second := _row_index(form, "stadium/capacity")
	assert_true(first >= 0 and second == first + 1, "stadium rows are not adjacent")
	var a := form._holders[first] as Control
	var b := form._holders[second] as Control
	assert_almost_eq(a.size.x, form.size.x, 0.5, "a simple row lost the full form width")
	assert_almost_eq(b.size.x, form.size.x, 0.5, "a simple row lost the full form width")
	assert_gt(b.position.y, a.position.y, "simple rows paired two-up")
	shell.wizard_flow.discard()


func test_the_classic_editor_layout_ignores_display_density() -> void:
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vp in [DESK, Vector2(960, 900), Vector2(913, 411), Vector2(411, 914)]:
			shell.size = vp
			shell.touch = vp.y < 620.0
			_edit()
			var wizard := shell.wizard
			var sheet: Rect2 = wizard._sheet.get_global_rect()
			var pane: Rect2 = wizard._pane.get_global_rect()
			row.append([sheet.position, sheet.size, pane.position, pane.size,
				wizard._pane.visible, wizard.wide_layout()])
			shell.wizard_flow.discard()
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the editor layout moved with display density")
	shell.touch = false
	shell.size = DESK


func _note_need(text: String, width: float) -> float:
	return _wrap_need(text, width, &"meta")


func _wrap_need(text: String, width: float, role: StringName) -> float:
	var font := UiTypography.font(role)
	if font == null:
		font = ThemeDB.fallback_font
	var px := UiTypography.size(role)
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px,
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	var line_h := maxf(font.get_height(px), 1.0)
	var lines := maxf(1.0, roundf(measured.y / line_h))
	var spacing := 3.0
	var loaded := UiTheme.theme()
	var type_name := StringName(UiTypography.TYPE_OF.get(role, &"Label"))
	if loaded != null and loaded.has_constant(&"line_spacing", type_name):
		spacing = float(loaded.get_constant(&"line_spacing", type_name))
	elif loaded != null and loaded.has_constant(&"line_spacing", &"Label"):
		spacing = float(loaded.get_constant(&"line_spacing", &"Label"))
	return ceilf(measured.y + (lines - 1.0) * spacing)


func _value_need(text: String, width: float) -> float:
	var font := UiTypography.font(&"body")
	if font == null:
		font = ThemeDB.fallback_font
	var px := UiTypography.size(&"body")
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px,
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	var line_h := maxf(font.get_height(px), 1.0)
	var lines := maxf(1.0, roundf(measured.y / line_h))
	var spacing := 3.0
	var loaded := UiTheme.theme()
	if loaded != null and loaded.has_constant(&"line_spacing", &"Label"):
		spacing = float(loaded.get_constant(&"line_spacing", &"Label"))
	return measured.y + (lines - 1.0) * spacing


func test_manager_copy_tables_cover_every_lever_and_personality_control() -> void:
	for lever in CustomClubSchema.LEVERS:
		var key := str(lever)
		assert_true(ManagerProfileCopy.lever_effect(key) != "", "no lever effect for %s" % key)
		assert_true(ManagerProfileCopy.lever_line(key, true).begins_with("✓ "),
			"active lever lacks the tick mark")
		assert_true(ManagerProfileCopy.lever_line(key, false).begins_with("· "),
			"idle lever lacks the dot mark")
	for key in CustomClubSchema.PERSONALITY_KEYS:
		var copy_key := str(key)
		assert_true(ManagerProfileCopy.slider_note(copy_key, {}) != "", "no note for %s" % copy_key)
		var ends: Array = ManagerProfileCopy.slider_ends(copy_key)
		assert_eq(ends.size(), 2, "slider ends for %s" % copy_key)
		assert_true(str(ends[0]) != "" and str(ends[1]) != "",
			"empty slider end for %s" % copy_key)
	for key in ["personality", "mentality", "levers", "trait"]:
		assert_true(ManagerProfileCopy.explain(key) != "", "no explanation for %s" % key)
	var guide := ManagerProfileCopy.lever_guide(["mentality", "marking"])
	assert_eq(guide.size(), CustomClubSchema.LEVERS.size(), "lever guide lost a line")
	assert_true(str(guide[0]["text"]).begins_with("✓ Mentality — "), "first guide line")
	assert_eq(guide[0]["tone"], &"text", "active lever tone")
	assert_true(str(guide[1]["text"]).begins_with("· Press — "), "second guide line")
	assert_eq(guide[1]["tone"], &"dim", "idle lever tone")


func test_patience_copy_follows_match_cadence() -> void:
	assert_eq(ManagerProfileCopy.low_minutes(), 7, "neutral patience minutes")
	assert_eq(ManagerProfileCopy.high_minutes(), 17, "maximum patience minutes")
	assert_eq(ManagerProfileCopy.low_minutes(),
		roundi(MatchCadence.tactics_gap({"patience": MatchCadence.NEUTRAL_PATIENCE}) / 60.0),
		"low minutes drifted from MatchCadence")
	assert_eq(ManagerProfileCopy.high_minutes(),
		roundi(MatchCadence.tactics_gap({"patience": 1.0}) / 60.0),
		"high minutes drifted from MatchCadence")
	for patience in [0.40, 0.52, 0.66, 0.85, 1.0]:
		var profile := {"patience": patience}
		var live := roundi(MatchCadence.tactics_gap(profile) / 60.0)
		var note := ManagerProfileCopy.patience_note(profile)
		assert_true(note.contains("7 min at 0.52 or below"), note)
		assert_true(note.contains("rising to 17 min at 1.00"), note)
		assert_true(note.contains("(now %d min)" % live), note)
		assert_eq(ManagerProfileCopy.slider_note("patience", profile), note,
			"patience slider note drifted")
	assert_eq(ManagerProfileCopy.slider_ends("patience")[0],
		"%d min" % ManagerProfileCopy.low_minutes(), "patience low end label")


func test_preset_matching_tolerates_sets_and_floats_and_clears_on_edit() -> void:
	var draft := CustomClubDraft.new(example, false)
	draft.apply_manager("steady_hand")
	assert_eq(ManagerProfileCopy.preset_match(draft.club["manager"]), "steady_hand",
		"default preset did not match")
	var status := ManagerProfileCopy.preset_status(draft.club["manager"])
	assert_eq(str(status["text"]), "Active preset: Steady Hand — steady hand.", status["text"])
	assert_eq(status["tone"], &"text", "active status tone")
	var manager: Dictionary = draft.club["manager"]
	(manager["levers"] as Array).reverse()
	assert_eq(ManagerProfileCopy.preset_match(manager), "steady_hand",
		"reordered levers broke the match")
	(manager["levers"] as Array).append("width")
	assert_eq(ManagerProfileCopy.preset_match(manager), "", "an extra lever still matched")
	manager["levers"] = (ManagerData.DEFAULT["levers"] as Array).duplicate()
	manager["press_trigger"] = ""
	assert_eq(ManagerProfileCopy.preset_match(manager), "steady_hand",
		"empty optional read as set")
	manager["press_trigger"] = "high"
	assert_eq(ManagerProfileCopy.preset_match(manager), "",
		"unexpected optional still matched")
	draft.apply_manager("high_press")
	manager = draft.club["manager"]
	assert_eq(ManagerProfileCopy.preset_match(manager), "high_press", "High Press did not match")
	var high_status := str(ManagerProfileCopy.preset_status(manager)["text"])
	assert_eq(high_status, "Active preset: High Press — relentless presser (starts matches with high press trigger and man marking).",
		high_status)
	var base_reactive := float(manager["reactive"])
	manager["reactive"] = base_reactive + 0.005
	assert_eq(ManagerProfileCopy.preset_match(manager), "high_press",
		"0.005 tolerance was not allowed")
	manager["reactive"] = base_reactive + 0.006
	assert_eq(ManagerProfileCopy.preset_match(manager), "", "0.006 drift still matched")
	manager["reactive"] = base_reactive
	manager["press_trigger"] = ""
	assert_eq(ManagerProfileCopy.preset_match(manager), "",
		"clearing kickoff press still matched High Press")
	manager["press_trigger"] = "high"
	manager["marking"] = ""
	assert_eq(ManagerProfileCopy.preset_match(manager), "",
		"clearing kickoff marking still matched High Press")
	draft.apply_manager("steady_hand")
	manager = draft.club["manager"]
	manager["trait"] = "something else"
	var mix := ManagerProfileCopy.preset_status(manager)
	assert_eq(str(mix["text"]), "Custom mix — edited from presets.", mix["text"])
	assert_eq(mix["tone"], &"dim", "custom mix tone")
	manager["trait"] = "steady hand"
	manager["risk"] = float(manager["risk"]) - 0.006
	assert_eq(ManagerProfileCopy.preset_match(manager), "", "a risk edit kept the highlight")
	manager["risk"] = ManagerData.DEFAULT["risk"]
	manager["mentality"] = "positive"
	assert_eq(ManagerProfileCopy.preset_match(manager), "", "a mentality edit kept the highlight")


func test_narrow_wrapped_notes_fit_the_default_body_font() -> void:
	shell.touch = true
	shell.size = Vector2(411, 914)
	var draft := _edit()
	var age := int(draft.read("players/0/age"))
	draft.write("players/0/age", age + 1 if age < 40 else age - 1)
	shell.wizard_flow.press("step:3")
	shell.wizard_flow.press("pick:stature=giant" if str(draft.club.get("stature", "")) != "giant" \
		else "pick:stature=minnow")
	for step in [3, 4]:
		CustomClubActions.go(draft, step)
		shell.wizard_flow.refresh()
		var form := shell.wizard.form
		for i in range(form.rows.size()):
			var row: Dictionary = form.rows[i]
			if str(row.get("kind", "")) != "note":
				continue
			var holder := form._holders[i] as Control
			var note := holder.get_node("Note") as Label
			assert_gte(holder.size.y, _note_need(note.text, note.size.x) - 0.5,
				"note row is too short on step %d: %s" % [step + 1, note.text])
			assert_gte(note.size.y, _note_need(note.text, note.size.x) - 0.5,
				"note text is clipped on step %d: %s" % [step + 1, note.text])
		if step == 4:
			var note_at := -1
			for i in range(form.rows.size()):
				var row: Dictionary = form.rows[i]
				if str(row.get("kind", "")) == "note" \
						and str(row.get("label", "")).contains("Custom edits active"):
					note_at = i
			assert_true(note_at >= 0, "the custom-edits notice is missing")
			if note_at >= 0 and note_at + 1 < form._holders.size():
				var note_rect := (form._holders[note_at] as Control).get_global_rect()
				var next_rect := (form._holders[note_at + 1] as Control).get_global_rect()
				assert_gte(next_rect.position.y, note_rect.end.y + 7.5,
					"the custom-edits notice overlaps the first player row")
	shell.wizard_flow.discard()


func test_manager_step_shows_copy_ends_lever_guide_and_highlight() -> void:
	var cases := [[Vector2(1600, 900), false], [Vector2(913, 411), true], [Vector2(411, 914), true]]
	for item in cases:
		shell.touch = bool(item[1])
		shell.size = item[0]
		var draft := _edit()
		shell.wizard_flow.press("step:6")
		assert_eq(draft.step, 6, "Manager step did not open")
		var form := shell.wizard.form
		var notes: Array = []
		var slider_rows: Array = []
		for row_v in form.rows:
			var row: Dictionary = row_v
			if str(row.get("kind", "")) == "note":
				notes.append(str(row.get("label", "")))
			elif str(row.get("kind", "")) == "slider":
				slider_rows.append(row)
		assert_true(notes.has(ManagerProfileCopy.explain("personality")), "preset copy missing")
		assert_true(notes.has("Active preset: Steady Hand — steady hand."), "status note missing")
		assert_true(notes.has(ManagerProfileCopy.explain("mentality")), "mentality copy missing")
		assert_true(notes.has(ManagerProfileCopy.explain("levers")), "levers copy missing")
		assert_true(notes.has(ManagerProfileCopy.explain("trait")), "trait copy missing")
		for line in ManagerProfileCopy.lever_guide(draft.club["manager"]["levers"]):
			assert_true(notes.has(str(line["text"])), "lever guide line missing: %s" % line["text"])
		assert_eq(slider_rows.size(), 5, "personality slider count")
		for row_v in slider_rows:
			var row: Dictionary = row_v
			assert_true(str(row.get("low_text", "")) != "" and str(row.get("high_text", "")) != "",
				"slider %s lost an end label" % row.get("path"))
			var mkey := str(row.get("path", "")).trim_prefix("manager/")
			var mval := float(draft.read("manager/" + mkey))
			assert_eq(str(row.get("value", "")), ManagerProfileCopy.tag(mkey, mval),
				"manager slider %s tag at %s" % [mkey, item[0]])
			assert_false(str(row.get("value", "")).contains("."),
				"raw manager decimal %s at %s" % [mkey, item[0]])
		assert_true((form.doors["act:manager=steady_hand"] as SegmentButton).chosen,
			"active preset not highlighted at %s" % item[0])
		var form_w := form.size.x
		for holder_v in form._holders:
			var holder := holder_v as Control
			for child in holder.get_children():
				var node := child as Control
				assert_gte(node.position.x, -0.5, "%s starts left of form" % node.name)
				assert_lte(node.position.x + node.size.x, form_w + 0.5,
					"%s runs off form at %s" % [node.name, item[0]])
				if node.name == "Note":
					var label := node as Label
					assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "note not wrapped")
					assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING,
						"note still trims with an ellipsis")
					assert_gte(label.size.y, _note_need(label.text, label.size.x) - 0.5,
						"note clipped on %s: %s" % [item[0], label.text])
				if node.name == "LowEnd" or node.name == "HighEnd":
					var bar := holder.get_node("Bar") as Control
					assert_almost_eq(node.position.x, bar.position.x, 0.5, "end x off bar")
					assert_almost_eq(node.size.x, bar.size.x, 0.5, "end span off bar")
					assert_gte(node.position.y, bar.position.y + bar.size.y - 0.5,
						"end label not under the bar")
					assert_almost_eq(node.size.y, CustomClubForm.end_h(), 0.5,
						"end strip height")
		for i in range(form._holders.size() - 1):
			var first := form._holders[i] as Control
			var second := form._holders[i + 1] as Control
			assert_gte(second.position.y - (first.position.y + first.size.y), 7.5,
				"stacked rows closer than 8 units at %s" % item[0])
		if item[0] == Vector2(1600, 900):
			_tap("act:manager=high_press")
			assert_true((form.doors["act:manager=high_press"] as SegmentButton).chosen,
				"High Press did not highlight")
			assert_false((form.doors["act:manager=steady_hand"] as SegmentButton).chosen,
				"old preset stayed highlighted")
			_tap("act:lever=width")
			assert_false((form.doors["act:manager=high_press"] as SegmentButton).chosen,
				"editing a lever did not clear the highlight")
		shell.wizard_flow.discard()


func test_style_copy_tags_ends_notes_and_live_callouts() -> void:
	var table := _style_tag_table()
	var cuts := [[0.0, 0], [0.19, 0], [0.20, 1], [0.39, 1], [0.40, 2], [0.59, 2],
		[0.60, 3], [0.79, 3], [0.80, 4], [1.0, 4]]
	for pair in cuts:
		assert_eq(StyleProfileCopy.band(float(pair[0])), int(pair[1]),
			"style band at %.2f" % float(pair[0]))
		assert_eq(ManagerProfileCopy.band(float(pair[0])), int(pair[1]),
			"manager band at %.2f" % float(pair[0]))
	for key in CustomClubSchema.STYLE_KEYS:
		var k := str(key)
		var tags: Array = table[k]
		assert_eq(tags.size(), 5, "style tag table %s" % k)
		for i in range(5):
			var at := 0.1 + 0.2 * float(i)
			assert_eq(StyleProfileCopy.tag(k, at), str(tags[i]),
				"style tag %s band %d" % [k, i])
		var ends: Array = StyleProfileCopy.slider_ends(k)
		assert_eq(ends.size(), 2, "style ends %s" % k)
		assert_true(str(ends[0]) != "" and str(ends[1]) != "", "empty style end %s" % k)
		assert_true(StyleProfileCopy.explain(k) != "", "no style explain %s" % k)
	assert_eq(StyleProfileCopy.explain("formation"),
		"The shape your team starts in.", "formation note")
	assert_true(StyleProfileCopy.explain("second_formation").begins_with("Optional backup shape."),
		"second formation note")
	assert_true(StyleProfileCopy.explain("preset").contains("It never changes Step 7 (Manager)"),
		"style preset note")
	var draft := CustomClubDraft.new(CustomClubDefaults.build("Callout Test"), true)
	assert_eq(StyleProfileCopy.slider_note("style_possession", draft),
		StyleProfileCopy.explain("style_possession"), "plain style note changed")
	var line_note := StyleProfileCopy.slider_note("style_line", draft)
	assert_true(line_note.ends_with(
		"Held line height: now 25 m (8 m at 0.00, 42 m at 1.00)."), line_note)
	var press_note := StyleProfileCopy.slider_note("style_press", draft)
	assert_true(press_note.contains(
		"Press reach: now 12 m (5 m at 0.00, 18 m at 1.00; +4 m when the high press trigger is active)."),
		press_note)
	assert_true(press_note.contains(
		"Pressers: 1 below 0.35; 1–2 from 0.35 to 0.65 (2 when a press trigger fires); 2 outside your own third above 0.65."),
		press_note)
	assert_false(press_note.contains("At 0.72 or above"), press_note)
	var aggression_note := StyleProfileCopy.slider_note("style_aggression", draft)
	assert_true(aggression_note.ends_with(
		"The league average is 0.535, the neutral point for tackle wins and foul risk."),
		aggression_note)
	assert_false(aggression_note.contains("At 0.62 or above"), aggression_note)
	draft.write("tactics/style_press", 0.72)
	draft.write("tactics/style_aggression", 0.62)
	var high_press := StyleProfileCopy.slider_note("style_press", draft)
	assert_true(high_press.contains("Press reach: now 18 m"), high_press)
	assert_true(high_press.contains(
		"At 0.72 or above, matches start on the high press trigger (adds 4 m to press reach) unless the Manager step sets one."),
		high_press)
	var tight_mark := StyleProfileCopy.slider_note("style_aggression", draft)
	assert_true(tight_mark.contains(
		"At 0.62 or above, matches start on man marking unless the Manager step sets one."),
		tight_mark)
	draft.write("tactics/style_press", 0.10)
	draft.write("tactics/style_aggression", 0.10)
	draft.apply_manager("high_press")
	var set_press := StyleProfileCopy.slider_note("style_press", draft)
	assert_true(set_press.contains(
		"The Manager step sets the kick-off press trigger: high press trigger."), set_press)
	assert_true(set_press.contains("Press reach: now 10 m"), set_press)
	assert_false(set_press.contains("At 0.72 or above"), set_press)
	var set_mark := StyleProfileCopy.slider_note("style_aggression", draft)
	assert_true(set_mark.contains(
		"The Manager step sets the kick-off marking: man marking."), set_mark)
	assert_false(set_mark.contains("At 0.62 or above"), set_mark)
	draft.club["manager"]["press_trigger"] = "standard"
	draft.club["manager"]["marking"] = "zonal"
	var std_press := StyleProfileCopy.slider_note("style_press", draft)
	assert_true(std_press.contains(
		"The Manager step sets the kick-off press trigger: standard press."), std_press)
	assert_true(std_press.contains("Press reach: now 6 m"), std_press)
	var zonal := StyleProfileCopy.slider_note("style_aggression", draft)
	assert_true(zonal.contains(
		"The Manager step sets the kick-off marking: zonal marking."), zonal)


func test_manager_copy_tags_and_all_slider_tags_fit_the_tag_slot() -> void:
	var table := _manager_tag_table()
	for key in CustomClubSchema.PERSONALITY_KEYS:
		var k := str(key)
		var tags: Array = table[k]
		assert_eq(tags.size(), 5, "manager tag table %s" % k)
		for i in range(5):
			var at := 0.1 + 0.2 * float(i)
			assert_eq(ManagerProfileCopy.tag(k, at), str(tags[i]),
				"manager tag %s band %d" % [k, i])
		assert_eq(ManagerProfileCopy.tag(k, 0.5), "Balanced", "manager mid tag %s" % k)
	assert_eq(ManagerProfileCopy.tag("unknown", 0.5), "", "unknown manager tag key")
	assert_eq(StyleProfileCopy.tag("style_unknown", 0.5), "", "unknown style tag key")
	var font := UiTheme.body()
	if font == null:
		font = ThemeDB.fallback_font
	var all_tags: Array = []
	for key in StyleProfileCopy.TAGS.keys():
		all_tags.append_array(StyleProfileCopy.TAGS[key] as Array)
	for key in ManagerProfileCopy.TAGS.keys():
		all_tags.append_array(ManagerProfileCopy.TAGS[key] as Array)
	for raw in all_tags:
		var width := font.get_string_size(str(raw), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		assert_lte(width, CustomClubForm.TAG_W, "tag does not fit its 108-unit slot: %s" % raw)


func test_style_preset_highlight_status_and_matching() -> void:
	var draft := _new()
	_goto(5)
	var form := shell.wizard.form
	assert_eq(StyleProfileCopy.preset_match(draft), "steady_hand", "fresh club preset")
	assert_true((form.doors["act:style=steady_hand"] as SegmentButton).chosen,
		"fresh club did not highlight Steady Hand")
	assert_true(_notes().has("Active preset: Steady Hand — balanced style on a 4-2-3-1."),
		"fresh status line missing: %s" % str(_notes()))
	assert_eq(StyleProfileCopy.preset_status(draft)["tone"], &"text", "fresh status tone")
	var manager_before: Dictionary = (draft.club["manager"] as Dictionary).duplicate(true)
	for id in CustomClubPresets.ORDER:
		var sid := str(id)
		_tap("act:style=" + sid)
		var label := CustomClubPresets.label(sid)
		var summary := str(StyleProfileCopy.SUMMARY[sid])
		assert_eq(StyleProfileCopy.preset_match(draft), sid, "preset %s" % sid)
		assert_true((form.doors["act:style=" + sid] as SegmentButton).chosen,
			"preset %s not highlighted" % sid)
		assert_true(_notes().has("Active preset: %s — %s." % [label, summary]),
			"preset %s status missing" % sid)
		assert_eq(draft.club["manager"], manager_before,
			"style preset %s changed the manager" % sid)
	_tap("act:style=steady_hand")
	draft.write("tactics/style_possession", 0.505)
	shell.wizard_flow.refresh()
	assert_eq(StyleProfileCopy.preset_match(draft), "steady_hand", "0.005 tolerance broke")
	draft.write("tactics/style_possession", 0.506)
	shell.wizard_flow.refresh()
	assert_eq(StyleProfileCopy.preset_match(draft), "", "0.006 drift still matched")
	assert_false((shell.wizard.form.doors["act:style=steady_hand"] as SegmentButton).chosen,
		"edited style kept the highlight")
	var mix := StyleProfileCopy.preset_status(draft)
	assert_eq(str(mix["text"]), StyleProfileCopy.MIX_NOTE, "mix status text")
	assert_eq(mix["tone"], &"dim", "mix status tone")
	assert_true(_notes().has(StyleProfileCopy.MIX_NOTE), "mix status note missing")
	draft.write("tactics/style_possession", 0.5)
	draft.write("tactics/second_formation", "4-4-2")
	shell.wizard_flow.refresh()
	assert_eq(StyleProfileCopy.preset_match(draft), "steady_hand",
		"second formation affected the match")
	var other := ""
	for id in Formations.catalogue_ids():
		if str(id) != "4-2-3-1":
			other = str(id)
			break
	draft.write("tactics/formation", other)
	shell.wizard_flow.refresh()
	assert_eq(StyleProfileCopy.preset_match(draft), "", "formation change still matched")
	draft.write("tactics/formation", "4-2-3-1")
	shell.wizard_flow.refresh()
	assert_eq(StyleProfileCopy.preset_match(draft), "steady_hand",
		"restoring the formation did not match")


func test_style_step_shows_tags_notes_ends_and_fits_layouts() -> void:
	var cases := [[Vector2(1600, 900), false], [Vector2(913, 411), true],
		[Vector2(411, 914), true]]
	for item in cases:
		shell.touch = bool(item[1])
		shell.size = item[0]
		var draft := _new()
		_goto(5)
		var form := shell.wizard.form
		var formation_i := _row_index(form, "tactics/formation")
		var formation_note := _note_index(form, StyleProfileCopy.explain("formation"))
		var second_i := _row_index(form, "tactics/second_formation")
		var second_note := _note_index(form, StyleProfileCopy.explain("second_formation"))
		var preset_i := _segments_index(form, "Style preset")
		var preset_note := _note_index(form, StyleProfileCopy.explain("preset"))
		var status_i := _status_index(form)
		assert_true(formation_i >= 0 and formation_note > formation_i,
			"formation note missing at %s" % item[0])
		assert_true(second_i > formation_note and second_note > second_i,
			"second formation note missing at %s" % item[0])
		assert_true(preset_i > second_note and preset_note > preset_i,
			"preset note missing at %s" % item[0])
		assert_true(status_i > preset_note, "status line missing at %s" % item[0])
		assert_eq(str((form.rows[status_i] as Dictionary).get("label", "")),
			"Active preset: Steady Hand — balanced style on a 4-2-3-1.", "status text")
		assert_eq(str((form.rows[status_i] as Dictionary).get("tone", "")), "text",
			"status tone at %s" % item[0])
		assert_true((form.doors["act:style=steady_hand"] as SegmentButton).chosen,
			"fresh preset not highlighted at %s" % item[0])
		for key in CustomClubSchema.STYLE_KEYS:
			var k := str(key)
			var row := _row("tactics/" + k)
			assert_false(row.is_empty(), "missing style slider %s" % k)
			if row.is_empty():
				continue
			var at := _row_index(form, "tactics/" + k)
			assert_gt(at, status_i, "slider %s before status" % k)
			assert_lt(at + 1, form.rows.size(), "no note after %s" % k)
			var note_row: Dictionary = form.rows[at + 1]
			assert_eq(str(note_row.get("kind", "")), "note", "note after %s wrong kind" % k)
			assert_eq(str(note_row.get("label", "")),
				StyleProfileCopy.slider_note(k, draft), "live note for %s" % k)
			var ends: Array = StyleProfileCopy.slider_ends(k)
			assert_eq(str(row.get("low_text", "")), str(ends[0]), "low end %s" % k)
			assert_eq(str(row.get("high_text", "")), str(ends[1]), "high end %s" % k)
			var value := float(draft.read("tactics/" + k))
			assert_eq(str(row.get("value", "")), StyleProfileCopy.tag(k, value),
				"tag for %s" % k)
			assert_false(str(row.get("value", "")).contains("."), "raw decimal for %s" % k)
		for i in range(form.rows.size()):
			var row: Dictionary = form.rows[i]
			var holder := form._holders[i] as Control
			for child in holder.get_children():
				var node := child as Control
				assert_gte(node.position.x, -0.5, "%s starts left of form" % node.name)
				assert_lte(node.position.x + node.size.x, form.size.x + 0.5,
					"%s runs off form at %s" % [node.name, item[0]])
				if node.name == "Note":
					var label := node as Label
					assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
						"style note not wrapped")
					assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING,
						"style note trims")
					assert_gte(label.size.y, _note_need(label.text, label.size.x) - 0.5,
						"style note clipped on %s: %s" % [item[0], label.text])
			if str(row.get("kind", "")) != "slider":
				continue
			var bar := holder.get_node("Bar") as Control
			var value_label := holder.get_node("Value") as Label
			var low := holder.get_node("LowEnd") as Control
			var high := holder.get_node("HighEnd") as Control
			assert_eq(value_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT,
				"style tag not right-aligned")
			assert_eq(value_label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING,
				"style tag trims")
			assert_false(value_label.clip_text, "style tag clips")
			var base_h: float = CustomClubForm.row_h()
			var band_h: float = CustomClubForm.caption_h()
			var foot_h: float = CustomClubForm.end_h()
			var tag_w: float = maxf(CustomClubForm.TAG_W,
				ChromeRhythm.width(UiTypography.font(&"body"), value_label.text, &"body") + 2.0)
			var usable: float = holder.size.x
			var want_h: float = band_h + base_h + foot_h if form.narrow() else base_h + foot_h
			assert_almost_eq(holder.size.y, want_h, 0.5,
				"style slider row height at %s" % item[0])
			assert_almost_eq(value_label.position.x, usable - tag_w,
				0.5, "style tag x at %s" % item[0])
			assert_almost_eq(value_label.size.x, tag_w, 0.5,
				"style tag width at %s" % item[0])
			if not form.narrow():
				assert_almost_eq(value_label.position.y, 0.0, 0.5, "wide tag y")
				assert_almost_eq(value_label.size.y, base_h, 0.5, "wide tag h")
				assert_almost_eq(bar.position.x,
					usable * CustomClubForm.LABEL_SHARE, 0.5, "wide track x")
				assert_almost_eq(bar.position.x + bar.size.x,
					usable - tag_w - CustomClubForm.GAP, 0.5,
					"wide track end")
				assert_almost_eq(low.position.y, base_h, 0.5, "wide ends y")
				assert_almost_eq(low.size.x, bar.size.x, 0.5, "wide low end span")
				assert_almost_eq(high.size.x, bar.size.x, 0.5, "wide high end span")
			else:
				assert_almost_eq(value_label.position.y, 0.0, 0.5, "narrow tag y")
				assert_almost_eq(value_label.size.y, band_h, 0.5,
					"narrow tag h")
				assert_almost_eq(bar.position.x, 0.0, 0.5, "narrow track x")
				assert_almost_eq(bar.position.y, band_h, 0.5,
					"narrow track y")
				assert_almost_eq(bar.size.x, usable, 0.5, "narrow track width")
				assert_almost_eq(bar.size.y, base_h, 0.5, "narrow track h")
				assert_almost_eq(low.position.y,
					band_h + base_h, 0.5,
					"narrow ends y")
				assert_almost_eq(low.size.x, usable, 0.5, "narrow low end span")
				assert_almost_eq(high.size.x, usable, 0.5, "narrow high end span")
		shell.wizard_flow.discard()


func test_style_and_manager_live_drag_syncs_tags_notes_and_preset() -> void:
	var draft := _new()
	_goto(5)
	var form := shell.wizard.form
	var holder := _reveal_row(form, "tactics/style_press") as Control
	var press_at := _row_index(form, "tactics/style_press")
	var value_node := holder.get_node("Value") as Label
	var note_node := (form._holders[press_at + 1] as Control).get_node("Note") as Label
	var rows_before := form._holders.size()
	var bar := form.sliders["tactics/style_press"] as VolumeSlider
	var rect := bar.bar_rect()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	shell.handle_input(down, rect.position + Vector2(rect.size.x * 0.25, rect.size.y * 0.5))
	assert_almost_eq(float(draft.read("tactics/style_press")), 0.25, 0.011,
		"drag start did not land")
	assert_eq(value_node.text, "Low", "tag did not update at drag start")
	assert_false(note_node.text.contains("At 0.72 or above"), note_node.text)
	var motion := InputEventMouseMotion.new()
	shell.handle_input(motion, rect.position + Vector2(rect.size.x * 0.80, rect.size.y * 0.5))
	assert_almost_eq(float(draft.read("tactics/style_press")), 0.80, 0.011,
		"drag motion did not land")
	assert_eq(value_node.text, "Full Press", "tag did not update while dragging")
	assert_eq(note_node.text, StyleProfileCopy.slider_note("style_press", draft),
		"live note text did not update")
	assert_true(note_node.text.contains("Press reach: now 19 m"), note_node.text)
	assert_true(note_node.text.contains(
		"At 0.72 or above, matches start on the high press trigger (adds 4 m to press reach) unless the Manager step sets one."),
		note_node.text)
	assert_false((form.doors["act:style=steady_hand"] as SegmentButton).chosen,
		"preset highlight stayed on during the drag")
	assert_eq(str((form.rows[_status_index(form)] as Dictionary).get("label", "")),
		StyleProfileCopy.MIX_NOTE, "status line did not clear live")
	assert_eq(form._holders.size(), rows_before, "drag rebuilt the row count")
	assert_eq(form._holders[press_at], holder, "drag rebuilt the slider holder")
	assert_eq((form._holders[press_at] as Control).get_node("Value"), value_node,
		"drag rebuilt the value label")
	assert_eq((form._holders[press_at + 1] as Control).get_node("Note"), note_node,
		"drag rebuilt the note label")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(up, rect.end)
	assert_almost_eq(float(draft.read("tactics/style_press")), 0.80, 0.001,
		"release lost the dragged value")
	assert_eq(str(_row("tactics/style_press").get("value", "")), "Full Press",
		"release rebuilt the wrong tag")
	_goto(6)
	var manager_form := shell.wizard.form
	var m_holder := _reveal_row(manager_form, "manager/reactive") as Control
	var m_value := m_holder.get_node("Value") as Label
	var m_bar := manager_form.sliders["manager/reactive"] as VolumeSlider
	var m_rect := m_bar.bar_rect()
	var m_down := InputEventMouseButton.new()
	m_down.button_index = MOUSE_BUTTON_LEFT
	m_down.pressed = true
	shell.handle_input(m_down, m_rect.position + Vector2(m_rect.size.x * 0.10,
		m_rect.size.y * 0.5))
	assert_eq(m_value.text, "Very Calm", "manager tag did not update at drag start")
	var m_motion := InputEventMouseMotion.new()
	shell.handle_input(m_motion, m_rect.position + Vector2(m_rect.size.x * 0.95,
		m_rect.size.y * 0.5))
	assert_eq(m_value.text, "Instant", "manager tag did not update while dragging")
	var m_up := InputEventMouseButton.new()
	m_up.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(m_up, m_rect.end)
	assert_eq(str(_row("manager/reactive").get("value", "")), "Instant",
		"manager release rebuilt the wrong tag")
	var patience_at := _row_index(manager_form, "manager/patience")
	assert_gte(patience_at, 0, "manager patience row missing")
	if patience_at >= 0:
		_reveal_row(manager_form, "manager/patience")
		var p_note_holder := manager_form._holders[patience_at + 1] as Control
		var p_note := p_note_holder.get_node("Note") as Label
		var p_bar := manager_form.sliders["manager/patience"] as VolumeSlider
		var p_rect := p_bar.bar_rect()
		var p_down := InputEventMouseButton.new()
		p_down.button_index = MOUSE_BUTTON_LEFT
		p_down.pressed = true
		shell.handle_input(p_down, p_rect.position + Vector2(p_rect.size.x * 0.05,
			p_rect.size.y * 0.5))
		assert_eq(p_note.text, ManagerProfileCopy.slider_note("patience", draft.club["manager"]),
			"manager note did not update at drag start")
		var p_motion := InputEventMouseMotion.new()
		shell.handle_input(p_motion, p_rect.position + Vector2(p_rect.size.x * 0.95,
			p_rect.size.y * 0.5))
		assert_eq(p_note.text, ManagerProfileCopy.slider_note("patience", draft.club["manager"]),
			"manager note did not update while dragging")
		var p_up := InputEventMouseButton.new()
		p_up.button_index = MOUSE_BUTTON_LEFT
		shell.handle_input(p_up, p_rect.end)
		assert_eq(p_note.text, ManagerProfileCopy.slider_note("patience", draft.club["manager"]),
			"manager note lost its live text")
		var p_row: Dictionary = manager_form.rows[patience_at + 1]
		assert_almost_eq(p_note_holder.size.y,
			manager_form.row_height(p_row, p_note_holder.size.x), 0.5,
			"manager note row height did not re-settle")
		assert_gte(p_note_holder.size.y, _note_need(p_note.text, p_note.size.x) - 0.5,
			"manager note clipped after the drag")
	shell.wizard_flow.discard()


func test_custom_club_style_form_scales_notes_captions_segments_and_gutter() -> void:
	var body_font := UiTypography.font(&"body")
	var meta_font := UiTypography.font(&"meta")
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		for item in [[Vector2(1643, 900), false], [Vector2(411, 914), true]]:
			shell.touch = bool(item[1])
			shell.size = item[0]
			shell.ui_scale = 1.0
			_new()
			_goto(5)
			var form := shell.wizard.form
			assert_gt(form.max_scroll(), 0.0,
				"style form did not overflow at %s x%s" % [item[0], density])
			assert_true(form._thumb.visible,
				"overflowing style form hid its thumb at %s x%s" % [item[0], density])
			var band_h: float = CustomClubForm.caption_h()
			var base_h: float = CustomClubForm.row_h()
			var foot_h: float = CustomClubForm.end_h()
			var body_box: float = ChromeRhythm.box_h(body_font, &"body")
			assert_gte(band_h, CustomClubForm.CAPTION_H - 0.01,
				"caption band fell below its floor at density %s" % density)
			assert_gte(band_h, body_box + ChromeRhythm.CLEAR - 0.01,
				"caption band lost its clearance at density %s" % density)
			assert_gte(base_h, CustomClubForm.ROW_H - 0.01,
				"row height fell below the touch floor at density %s" % density)
			assert_gte(foot_h, ChromeRhythm.box_h(meta_font, &"meta") - 0.01,
				"end strip lost its line box at density %s" % density)
			var usable: float = maxf(form.size.x - CustomClubFormLayout.SCROLL_GUTTER, 1.0)
			var thumb := form._thumb as Control
			assert_almost_eq(thumb.position.x, form.size.x - 5.0, 0.5,
				"thumb left its gutter at density %s" % density)
			assert_almost_eq(thumb.size.x, 3.0, 0.5,
				"thumb lost its width at density %s" % density)
			assert_gte(thumb.position.x, usable + 8.0 - 0.5,
				"thumb crowded the rows at density %s" % density)
			for i in range(form.rows.size()):
				var row: Dictionary = form.rows[i]
				var holder := form._holders[i] as Control
				var kind := str(row.get("kind", ""))
				assert_almost_eq(holder.size.x, usable, 0.5,
					"row %d ignored the gutter at %s x%s" % [i, item[0], density])
				assert_almost_eq(holder.size.y, form.row_height(row, usable), 0.5,
					"row %d height drifted at %s x%s" % [i, item[0], density])
				if i + 1 < form._holders.size():
					var next := form._holders[i + 1] as Control
					var gap := float(next.get_meta("rest_y", 0.0)) \
						- (float(holder.get_meta("rest_y", 0.0)) + holder.size.y)
					assert_gte(gap, 7.5,
						"rows %d/%d closer than 8u at %s x%s" % [i, i + 1, item[0], density])
				for child in holder.get_children():
					var node := child as Control
					assert_lte(node.position.x + node.size.x, usable + 0.5,
						"%s runs into the gutter at %s x%s" % [node.name, item[0], density])
				if kind != "note":
					continue
				var note := holder.get_node("Note") as Label
				var need := _note_need(note.text, note.size.x)
				assert_gte(holder.size.y, need - 0.5,
					"note row clipped at %s x%s: %s" % [item[0], density, note.text])
				assert_gte(note.size.y, need - 0.5,
					"note text clipped at %s x%s: %s" % [item[0], density, note.text])
			var segments_at := _segments_index(form, "Style preset")
			assert_gte(segments_at, 0, "style preset segment row missing")
			if segments_at >= 0:
				var seg_row: Dictionary = form.rows[segments_at]
				var seg_holder := form._holders[segments_at] as Control
				var caption := seg_holder.get_node("Label") as Label
				assert_eq(caption.vertical_alignment, VERTICAL_ALIGNMENT_TOP,
					"segment caption is not top aligned at density %s" % density)
				assert_almost_eq(caption.size.y, band_h, 0.5,
					"segment caption band drifted at density %s" % density)
				var options: Array = seg_row.get("options", [])
				var per: int = CustomClubFormLayout.per_line_segments(usable, options)
				assert_true(per >= 1 and per <= options.size(),
					"style preset per-line count %d out of range" % per)
				var widest := 0.0
				for raw in options:
					var option_label := str((raw as Dictionary).get("label", ""))
					widest = maxf(widest, ChromeRhythm.plate_w(option_label, meta_font, &"meta",
						CustomClubFormRows.SEG_MIN) + 2.0)
				var each := (usable - CustomClubForm.GAP * float(per - 1)) / float(per)
				assert_gte(each, widest - 0.5,
					"preset columns too narrow for the widest label at %s x%s" % [item[0], density])
				for j in range(options.size()):
					var seg := seg_holder.get_node("Seg%d" % j) as SegmentButton
					var col := j % per
					var line := int(j / per)
					assert_almost_eq(seg.size.x, each, 0.5,
						"preset %d width uneven at density %s" % [j, density])
					assert_almost_eq(seg.size.y, base_h, 0.5,
						"preset %d height drifted at density %s" % [j, density])
					assert_gte(seg.size.y, SegmentButton.HEIGHT - 0.5,
						"preset %d under the tap floor at density %s" % [j, density])
					assert_almost_eq(seg.position.x,
						float(col) * (each + CustomClubForm.GAP), 0.5,
						"preset %d column off at density %s" % [j, density])
					var want_y := band_h + float(line) * (base_h + CustomClubForm.GAP)
					assert_almost_eq(seg.position.y, want_y, 0.5,
						"preset %d row off at density %s" % [j, density])
					if col > 0:
						var prev := seg_holder.get_node("Seg%d" % (j - 1)) as Control
						assert_almost_eq(seg.position.x - (prev.position.x + prev.size.x),
							CustomClubForm.GAP, 0.5,
							"preset %d gap off at density %s" % [j, density])
					elif line == 0:
						assert_gte(seg.position.y - body_box, ChromeRhythm.CLEAR - 0.5,
							"segment caption touched the buttons at density %s" % density)
					var box := seg.get_theme_stylebox("normal") as StyleBoxFlat
					assert_not_null(box, "preset %d lost its stylebox" % j)
					if box != null:
						assert_gte(box.content_margin_left, ChromeRhythm.INSET_X - 0.01,
							"preset %d lost its left inset" % j)
						assert_gte(box.content_margin_right, ChromeRhythm.INSET_X - 0.01,
							"preset %d lost its right inset" % j)
						assert_gte(box.content_margin_top, ChromeRhythm.INSET_Y - 0.01,
							"preset %d lost its top inset" % j)
						assert_gte(box.content_margin_bottom, ChromeRhythm.INSET_Y - 0.01,
							"preset %d lost its bottom inset" % j)
					assert_lt(seg.position.x + seg.size.x, usable + 0.5,
						"preset %d crossed the gutter at density %s" % [j, density])
				var used_lines := ceili(float(options.size()) / float(per))
				assert_almost_eq(seg_holder.size.y,
					band_h + float(used_lines) * (base_h + CustomClubForm.GAP) - CustomClubForm.GAP,
					0.5, "segment row height drifted at density %s" % density)
			if form.narrow():
				var formation_at := _row_index(form, "tactics/formation")
				assert_gte(formation_at, 0, "formation row missing")
				if formation_at >= 0:
					var f_holder := form._holders[formation_at] as Control
					var f_caption := f_holder.get_node("Label") as Label
					var f_field := f_holder.get_node("Field") as Control
					assert_eq(f_caption.vertical_alignment, VERTICAL_ALIGNMENT_TOP,
						"stacked caption is not top aligned at density %s" % density)
					assert_almost_eq(f_caption.size.y, band_h, 0.5,
						"stacked caption band drifted at density %s" % density)
					assert_gte(f_field.position.y - body_box, ChromeRhythm.CLEAR - 0.5,
						"stacked caption touched its field at density %s" % density)
			shell.wizard_flow.discard()
	TestPanelGrid.sync(1.0)
	shell.touch = false
	shell.size = DESK


func _assert_wizard_layout(wizard: CustomClubWizard, design: Vector2, wide: bool) -> void:
	var rail := wizard._rail_box.get_global_rect()
	var sheet := wizard._sheet.get_global_rect()
	var pane := wizard._pane.get_global_rect()
	var form := wizard.form.get_global_rect()
	var foot_top := minf(wizard._prev.get_global_rect().position.y,
		wizard._next.get_global_rect().position.y)
	assert_eq(UiRobotAudit.check_wizard_band_clearance("custom-club-editor", wizard).size(), 0,
		"the audit caught a band-clearance finding")
	assert_gte(sheet.position.x, 24.0 - 0.5, "sheet outsets the left margin")
	assert_lte(sheet.end.x, design.x - 24.0 + 0.5, "sheet outsets the right margin")
	if wide:
		assert_almost_eq(sheet.position.y, pane.position.y, 0.5, "sheet/pane top misalign")
		assert_almost_eq(sheet.end.y, pane.end.y, 0.5, "sheet/pane bottom misalign")
		assert_almost_eq(sheet.position.y - rail.end.y, 12.0, 0.5, "rail to sheet gap")
		assert_almost_eq(foot_top - sheet.end.y, 12.0, 0.5, "sheet to footer gap")
		assert_almost_eq(form.position.x - sheet.position.x, 12.0, 0.5, "form left inset")
		assert_almost_eq(sheet.end.x - form.end.x, 12.0, 0.5, "form right inset")
		assert_almost_eq(form.position.y - sheet.position.y, 12.0, 0.5, "form top inset")
		assert_almost_eq(sheet.end.y - form.end.y, 12.0, 0.5, "form bottom inset")
		var avail := pane.position.x - 24.0 - 24.0
		assert_almost_eq(sheet.size.x, minf(avail, CustomClubWizard.FORM_MAX + 24.0), 0.5,
			"wide sheet width")
	else:
		assert_almost_eq(sheet.size.x, minf(design.x - 48.0, CustomClubWizard.FORM_MAX + 16.0),
			0.5, "narrow sheet width")
		assert_almost_eq(form.position.x - sheet.position.x, 8.0, 0.5, "narrow form left inset")
		assert_almost_eq(sheet.end.x - form.end.x, 8.0, 0.5, "narrow form right inset")
		assert_almost_eq(form.position.y - sheet.position.y, 8.0, 0.5, "narrow form top inset")
		assert_almost_eq(sheet.end.y - form.end.y, 8.0, 0.5, "narrow form bottom inset")
		if wizard._pane.visible:
			assert_almost_eq(pane.position.y - rail.end.y, 12.0, 0.5, "rail to strip gap")
			assert_almost_eq(sheet.position.y - pane.end.y, 12.0, 0.5, "strip to sheet gap")
		else:
			assert_almost_eq(sheet.position.y - rail.end.y, 12.0, 0.5, "rail to sheet gap")
		assert_almost_eq(foot_top - sheet.end.y, 12.0, 0.5, "sheet to footer gap")


func test_the_editor_form_leaves_one_exact_gap_below_its_last_row() -> void:
	var form := CustomClubForm.new()
	form.size = Vector2(520.0, 180.0)
	add_child(form)
	form.show_rows([
		{"kind": "head", "label": "Identity"},
		{"kind": "text", "label": "Name", "path": "identity/name", "value": "Redwood Athletic"},
		{"kind": "text", "label": "Short name", "path": "identity/short", "value": "Redwood"},
		{"kind": "text", "label": "Abbreviation", "path": "identity/abbr", "value": "RWA"},
	])
	var last_bottom := 0.0
	for holder in form._holders:
		var ctrl := holder as Control
		last_bottom = maxf(last_bottom, ctrl.position.y + ctrl.size.y)
	assert_gt(form.max_scroll(), 0.0, "the short form window did not overflow")
	assert_almost_eq(form._content_h, last_bottom, 0.01,
		"the editor form content height is not the bottom of its last row")
	assert_almost_eq(form.content_height - form._content_h, 24.0, 0.01,
		"the editor form did not add one exact 24-unit trailing gap")
	assert_almost_eq((form._holders[0] as Control).size.x,
		form.size.x - CustomClubFormLayout.SCROLL_GUTTER, 0.5,
		"an overflowing editor form did not reserve the scrollbar gutter")
	assert_true(form._thumb.visible, "an overflowing form hid its scrollbar thumb")
	form.scroll_by(1.0e7)
	assert_almost_eq(last_bottom - form.scroll,
		form.size.y - 24.0, 0.01,
		"the scrolled editor form did not end 24 units past its last row")
	form.size = Vector2(520.0, 400.0)
	form.settle()
	assert_almost_eq(form.content_height, form._content_h, 0.01,
		"a fitting editor form added trailing pad")
	assert_eq(form.max_scroll(), 0.0, "a fitting editor form started scrolling")
	for holder in form._holders:
		assert_almost_eq((holder as Control).size.x, form.size.x, 0.5,
			"a fitting editor form left a gutter margin")
	assert_false(form._thumb.visible, "a fitting editor form still showed its thumb")
	form.free()


func _academy_rows() -> Dictionary:
	var out := {"steppers": {}, "effects": {}, "notes": [], "heads": []}
	for raw in shell.wizard.form.rows:
		var row: Dictionary = raw
		var kind := str(row.get("kind", ""))
		if kind == "stepper":
			out["steppers"][str(row.get("path", ""))] = str(row.get("value", ""))
		elif kind == "info":
			out["effects"][str(row.get("label", ""))] = str(row.get("value", ""))
		elif kind == "note":
			(out["notes"] as Array).append(str(row.get("label", "")))
		elif kind == "head":
			(out["heads"] as Array).append(str(row.get("label", "")))
	return out


func test_academy_step_explains_grades_and_updates_each_effect_live() -> void:
	var draft := _edit()
	_tap("step:7")
	assert_eq(draft.step, 7, "the rail did not open Academy")
	var rows := _academy_rows()
	var steppers: Dictionary = rows["steppers"]
	assert_eq(steppers.size(), 3, "academy lost a stepper")
	for key in ["facilities", "coaching", "mentoring"]:
		assert_eq(str(steppers.get("academy/" + key, "")), "3 · Average",
			"%s did not show its grade word" % key)
		assert_has(rows["notes"], AcademyGradeEffects.description(key),
			"%s lost its description" % key)
	var effects: Dictionary = rows["effects"]
	assert_eq(effects.size(), 5, "the effect block lost a row")
	assert_eq(str(effects.get("Growth speed", "")), "Average", "growth at 3+3")
	assert_eq(str(effects.get("Decline after peak", "")), "Average", "decline at 3+3")
	assert_eq(str(effects.get("New youth potential", "")),
		"Usually +10 to +14 above start (~2.3% chance of a rare elite prospect, cap 99)",
		"potential at 3+3")
	assert_eq(str(effects.get("Mentor boost", "")),
		"Mentored players improve 12% faster", "mentor boost at 3")
	assert_eq(str(effects.get("Players with a mentor now", "")),
		"6 of 12 developing players (est.)", "the wizard mentor count drifted")
	assert_has(rows["notes"], AcademyGradeEffects.mentor_note(true), "missing mentor note")
	assert_has(rows["notes"], AcademyGradeEffects.what_changes(), "missing what-changes note")
	assert_has(rows["heads"], "HOW THESE GRADES WORK", "missing grades-work heading")
	_tap("inc:academy/facilities")
	assert_eq(int(draft.read("academy/facilities")), 4, "the raw Facilities grade did not step")
	rows = _academy_rows()
	assert_eq(str((rows["steppers"] as Dictionary).get("academy/facilities", "")),
		"4 · Good", "the Facilities word did not update")
	effects = rows["effects"]
	assert_eq(str(effects.get("Growth speed", "")), "7.5% faster than average",
		"growth did not update on press")
	assert_eq(str(effects.get("Decline after peak", "")), "3.75% slower than average",
		"decline did not update on press")
	assert_eq(str(effects.get("New youth potential", "")),
		"Usually +11 to +15 above start (~2.7% chance of a rare elite prospect, cap 99)",
		"potential did not update on press")
	_tap("inc:academy/mentoring")
	rows = _academy_rows()
	effects = rows["effects"]
	assert_eq(str((rows["steppers"] as Dictionary).get("academy/mentoring", "")),
		"4 · Good", "the Mentoring word did not update")
	assert_eq(str(effects.get("Mentor boost", "")),
		"Mentored players improve 16% faster", "mentor boost did not update on press")


func test_academy_info_rows_wrap_on_a_narrow_phone() -> void:
	shell.touch = true
	shell.size = Vector2(411, 914)
	var draft := _edit()
	CustomClubActions.go(draft, 7)
	shell.wizard_flow.refresh()
	var form := shell.wizard.form
	var target := {}
	var target_index := -1
	for i in range(form.rows.size()):
		var row: Dictionary = form.rows[i]
		if str(row.get("kind", "")) == "info" \
				and str(row.get("label", "")) == "New youth potential":
			target = row
			target_index = i
			break
	assert_false(target.is_empty(), "no New youth potential row")
	var tall := form.row_height(target, form.size.x)
	assert_gt(tall, CustomClubForm.ROW_H, "the long info row did not expand")
	var holder := form._holders[target_index] as Control
	var value := holder.get_node("Value") as Label
	assert_eq(value.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
		"the info value does not wrap")
	assert_eq(value.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING,
		"the info value still trims with ellipsis")
	assert_false(value.clip_text, "the info value clips")
	assert_eq(value.text,
		"Usually +10 to +14 above start (~2.3% chance of a rare elite prospect, cap 99)",
		"the info value lost text")
	assert_gte(value.size.y, tall - CustomClubForm.caption_h() - 0.5,
		"the info label is shorter than its wrapped row")
	assert_false(draft == null, "the draft closed")
func _row(path: String) -> Dictionary:
	for form in [shell.wizard.form, shell.wizard.inspector_form]:
		for raw in form.rows:
			var row: Dictionary = raw
			if str(row.get("path", "")) == path:
				return row
	return {}


func _reveal_row(form: CustomClubForm, path: String) -> Control:
	var at := _row_index(form, path)
	assert_gte(at, 0, "no row for %s" % path)
	if at < 0:
		return null
	var holder := form._holders[at] as Control
	var top := float(holder.get_meta("rest_y", 0.0))
	var view_h := maxf(form.size.y - form._pin_h, 1.0)
	var want := clampf(top - 24.0, 0.0, form.max_scroll())
	if top + holder.size.y > want + view_h:
		want = clampf(top + holder.size.y - view_h + 8.0, 0.0, form.max_scroll())
	form.scroll = want
	form.settle()
	return form._holders[at] as Control


func _row_index(form: CustomClubForm, path: String) -> int:
	for i in range(form.rows.size()):
		if str((form.rows[i] as Dictionary).get("path", "")) == path:
			return i
	return -1


func _note_index(form: CustomClubForm, text: String) -> int:
	for i in range(form.rows.size()):
		var row: Dictionary = form.rows[i]
		if str(row.get("kind", "")) == "note" and str(row.get("label", "")) == text:
			return i
	return -1


func _segments_index(form: CustomClubForm, label: String) -> int:
	for i in range(form.rows.size()):
		var row: Dictionary = form.rows[i]
		if str(row.get("kind", "")) == "segments" and str(row.get("label", "")) == label:
			return i
	return -1


func _status_index(form: CustomClubForm) -> int:
	for i in range(form.rows.size()):
		if str((form.rows[i] as Dictionary).get("status_id", "")) == "style_preset":
			return i
	return -1


func _notes(form: CustomClubForm = null) -> Array:
	var target: CustomClubForm = form if form != null else shell.wizard.form
	var out: Array = []
	for raw in target.rows:
		if str((raw as Dictionary).get("kind", "")) == "note":
			out.append(str((raw as Dictionary).get("label", "")))
	return out


func _style_tag_table() -> Dictionary:
	return {
		"style_possession": ["Very Low", "Low", "Balanced", "High", "Dominant"],
		"style_tempo": ["Very Slow", "Measured", "Balanced", "Fast", "Relentless"],
		"style_press": ["Stand Off", "Low", "Balanced", "High", "Full Press"],
		"style_line": ["Very Deep", "Deep", "Mid Block", "High", "Very High"],
		"style_width": ["Very Narrow", "Narrow", "Balanced", "Wide", "Very Wide"],
		"style_directness": ["Very Short", "Short", "Balanced", "Direct", "Long Ball"],
		"style_crossing": ["Rare", "Low", "Balanced", "Frequent", "Heavy"],
		"style_aggression": ["Cautious", "Controlled", "Balanced", "Hard", "Fierce"],
	}


func _manager_tag_table() -> Dictionary:
	return {
		"reactive": ["Very Calm", "Calm", "Balanced", "Reactive", "Instant"],
		"stubborn": ["Flexible", "Open", "Balanced", "Stubborn", "Rigid"],
		"risk": ["Very Safe", "Safe", "Balanced", "Bold", "All-Out"],
		"patience": ["Quick", "Active", "Balanced", "Patient", "Very Patient"],
		"sub_style": ["Very Late", "Late", "Balanced", "Early", "Proactive"],
	}


func _info(label: String) -> String:
	for raw in shell.wizard.form.rows:
		var row: Dictionary = raw
		if str(row.get("kind", "")) == "info" and str(row.get("label", "")) == label:
			return str(row.get("value", ""))
	return ""


func _field_text(path: String) -> String:
	for form in [shell.wizard.form, shell.wizard.inspector_form]:
		var panel: Control = form.doors.get("edit:" + path, null)
		if panel == null:
			continue
		var value := panel.get_node_or_null("Value") as Label
		return value.text if value != null else ""
	return ""


func _matched_ids(picker: NationPicker) -> Array:
	var out: Array = []
	for raw in picker.matched:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func test_nation_fields_show_full_name_and_code_with_fallbacks() -> void:
	var draft := _edit()
	assert_eq(str(_row("identity/nation").get("value", "")), "England (ENG)", "step 1 label")
	draft.write("identity/nation", "BIH")
	shell.wizard_flow.refresh()
	assert_eq(str(_row("identity/nation").get("value", "")), "Bosnia and Herzegovina (BIH)",
		"step 1 BIH label")
	_tap("step:6")
	draft.write("manager/nation", "BIH")
	shell.wizard_flow.refresh()
	assert_eq(str(_row("manager/nation").get("value", "")), "Bosnia and Herzegovina (BIH)",
		"step 6 BIH label")
	_tap("step:4")
	_tap("player:0")
	assert_eq(str(_row("players/0/nationality").get("value", "")), "England (ENG)",
		"step 8 England label")
	draft.write("players/0/nationality", "england")
	shell.wizard_flow.refresh()
	assert_eq(str(_row("players/0/nationality").get("value", "")), "England (ENG)",
		"step 8 lowercase label")
	_tap("step:8")
	assert_eq(_info("Nation"), "Bosnia and Herzegovina (BIH)", "step 9 label")
	assert_eq(MarketNationalities.label("Germany"), "Germany (GER)", "known name label")
	assert_eq(MarketNationalities.label("ger"), "Germany (GER)", "lowercase code label")
	assert_eq(MarketNationalities.label(""), "Stateless", "blank label")
	assert_eq(MarketNationalities.label("   "), "Stateless", "spaces label")
	assert_eq(MarketNationalities.label("Stateless"), "Stateless", "Stateless label")
	assert_eq(MarketNationalities.label("Atlantis"), "Atlantis", "unknown label")
	assert_eq(MarketNationalities.label(" BI "), "BI", "partial code label")
	for text in ["", "Disputed", "Atlantis"]:
		assert_false(MarketNationalities.label(text).ends_with(" ()"),
			"empty brackets for %s" % text)
	_tap("step:0")
	draft.write("identity/nation", "")
	shell.wizard_flow.refresh()
	assert_eq(str(_row("identity/nation").get("value", "")), "Stateless", "blank nation row")
	draft.write("identity/nation", "Atlantis")
	shell.wizard_flow.refresh()
	assert_eq(str(_row("identity/nation").get("value", "")), "Atlantis", "unknown nation row")
	draft.write("identity/nation", "BI")
	shell.wizard_flow.refresh()
	assert_eq(str(_row("identity/nation").get("value", "")), "BI", "partial nation row")


func test_nation_pickers_list_in_full_name_order() -> void:
	var codes: Array = CustomClubSteps.nation_codes()
	assert_eq(str(codes[0]), "AFG", "club nation list did not start at Afghanistan")
	assert_eq(str(codes[codes.size() - 1]), "ZIM", "club nation list did not end at Zimbabwe")
	assert_eq(codes.find("GHA"), codes.find("GER") + 1, "Germany did not precede Ghana")
	assert_false(codes.has(""), "Stateless was offered for club nation")
	var names: Array = CustomClubSquadRows.nationalities()
	assert_eq(str(names[0]), "Afghanistan", "player list did not start at Afghanistan")
	assert_eq(str(names[names.size() - 1]), "Zimbabwe", "player list did not end at Zimbabwe")
	assert_eq(names.find("Ghana"), names.find("Germany") + 1, "Germany did not precede Ghana")
	assert_eq(names.find("Stateless"), names.find("St Lucia") + 1, "Stateless left its place")
	assert_eq(names.find("Sudan"), names.find("Stateless") + 1, "Stateless left its place")
	var draft := _edit()
	_tap("nation:identity/nation")
	var picker := shell.wizard.nation_picker
	assert_eq(picker.matched.size(), 169, "club picker did not list the 169 coded nations")
	assert_eq(_matched_ids(picker)[0], "AFG", "club picker did not start at Afghanistan")
	assert_eq(_matched_ids(picker)[168], "ZIM", "club picker did not end at Zimbabwe")
	assert_false(_matched_ids(picker).has(""), "Stateless was offered for club nation")
	assert_eq(str((picker.matched[0] as Dictionary).get("label", "")), "Afghanistan (AFG)",
		"first club label wrong")
	_key(KEY_ESCAPE)
	_tap("step:6")
	_tap("nation:manager/nation")
	assert_eq(picker.matched.size(), 169, "manager picker did not list coded nations")
	assert_eq(_matched_ids(picker)[0], "AFG", "manager picker did not start at Afghanistan")
	assert_eq(_matched_ids(picker)[168], "ZIM", "manager picker did not end at Zimbabwe")
	_key(KEY_ESCAPE)
	_tap("step:4")
	_tap("player:0")
	_tap("nation:players/0/nationality")
	assert_eq(picker.matched.size(), 170, "player picker did not list all 170 rows")
	var ids := _matched_ids(picker)
	assert_eq(ids[0], "Afghanistan", "player picker did not start at Afghanistan")
	assert_eq(ids[ids.size() - 1], "Zimbabwe", "player picker did not end at Zimbabwe")
	assert_eq(ids.find("Stateless"), ids.find("St Lucia") + 1, "Stateless left its place")
	assert_eq(ids.find("Sudan"), ids.find("Stateless") + 1, "Stateless left its place")
	_key(KEY_ESCAPE)
	assert_eq(draft.nation_open, "", "Esc did not close the player picker")
	assert_eq(draft.player, 0, "Esc closed the player inspector")


func test_nation_rows_open_the_picker_until_esc_and_never_raw_focus() -> void:
	var draft := _edit()
	var form := shell.wizard.form
	assert_true(form.doors.get("edit:identity/nation", null) == null,
		"nation kept a raw focus door")
	assert_true(form.doors.get("next:identity/nation", null) == null,
		"nation kept a next arrow")
	assert_true(form.doors.get("prev:identity/nation", null) == null,
		"nation kept a prev arrow")
	_tap("nation:identity/nation")
	assert_eq(draft.focus, "", "opening the picker focused a raw field")
	assert_eq(draft.nation_open, "identity/nation", "the trigger did not open the picker")
	assert_eq(draft.nation_query, "", "the picker did not open with an empty query")
	var trigger := form.doors["nation:identity/nation"] as FloorSelect
	assert_true(trigger.opened, "the open picker did not light the trigger")
	_type("ger")
	assert_eq(draft.nation_query, "ger", "typing did not edit the query")
	assert_eq(str(draft.read("identity/nation")), example["identity"]["nation"],
		"typing changed the stored nation")
	assert_eq(draft.focus, "", "typing the query focused a raw field")
	_key(KEY_ESCAPE)
	assert_eq(draft.nation_open, "", "Esc did not close the picker")
	assert_eq(draft.nation_query, "", "closing did not clear the query")
	assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT, "Esc left the editor")
	assert_eq(str(draft.read("identity/nation")), example["identity"]["nation"],
		"Esc changed the nation")
	_tap("step:6")
	_tap("nation:manager/nation")
	_type("germany")
	_key(KEY_ENTER)
	assert_eq(str(draft.read("manager/nation")), "GER", "Enter did not choose the active country")
	assert_eq(draft.nation_open, "", "Enter left the picker open")
	_tap("step:4")
	_tap("player:0")
	_tap("nation:players/0/nationality")
	_type("stateless")
	_key(KEY_ENTER)
	assert_eq(str(draft.read("players/0/nationality")), "Stateless",
		"Enter did not store the player full name")
	assert_eq(draft.player, 0, "choosing a player nation closed the inspector")
	assert_eq(draft.nation_open, "", "choosing a player nation left the picker open")


func test_nation_edits_keep_saved_json_codes_and_names() -> void:
	var draft := _edit()
	_tap("nation:identity/nation")
	_type("bih")
	_tap("nation:pick:BIH")
	_tap("step:6")
	_tap("nation:manager/nation")
	_type("ger")
	_tap("nation:pick:GER")
	_tap("step:4")
	_tap("player:0")
	_tap("nation:players/0/nationality")
	_type("germany")
	_tap("nation:pick:Germany")
	shell.wizard_flow.refresh()
	assert_eq(str(draft.read("identity/nation")), "BIH", "club pick did not write the code")
	assert_eq(str(draft.read("manager/nation")), "GER", "manager pick did not write the code")
	assert_eq(str(draft.read("players/0/nationality")), "Germany",
		"player pick did not write the full name")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_tap("save")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "save did not return to the list")
	var stored := CustomClubStore.read(str(example["id"]))
	assert_true(bool(stored.get("ok", false)), "the club did not save")
	var club: Dictionary = stored["club"]
	assert_eq(str(club["identity"]["nation"]), "BIH", "identity nation was not a raw code")
	assert_eq(str(club["manager"]["nation"]), "GER", "manager nation was not a raw code")
	assert_eq(str(club["players"][0]["nationality"]), "Germany", "player nationality changed")
	draft = _edit()
	_tap("nation:identity/nation")
	_type("gha")
	_tap("nation:pick:GHA")
	_tap("save")
	stored = CustomClubStore.read(str(example["id"]))
	club = stored["club"]
	assert_eq(str(club["identity"]["nation"]), "GHA", "the picker wrote a display string")
	for value in [club["identity"]["nation"], club["manager"]["nation"],
			club["players"][0]["nationality"]]:
		assert_false(str(value).contains("("), "a display suffix was stored")


func _assert_nation_row(path: String, expected: String, flagged: bool = true) -> void:
	var form: CustomClubForm = shell.wizard.form
	if path.begins_with("players/"):
		form = shell.wizard.inspector_form
	assert_eq(str(_row(path).get("text", "")), expected, "wrong nation label for %s" % path)
	assert_true(form.doors.get("edit:" + path, null) == null, "%s kept raw focus" % path)
	assert_true(form.doors.get("prev:" + path, null) == null, "%s kept a prev arrow" % path)
	assert_true(form.doors.get("next:" + path, null) == null, "%s kept a next arrow" % path)
	var trigger := form.doors.get("nation:" + path, null) as FloorSelect
	assert_true(trigger != null, "missing nation trigger for %s" % path)
	if trigger == null:
		return
	assert_gte(trigger.size.y, 44.0, "%s trigger is under 44 tall" % path)
	assert_lte(trigger.position.x + trigger.size.x, form.size.x + 0.5,
		"%s trigger runs past the form" % path)
	assert_eq(trigger.label_text(), expected, "%s trigger lost the full name" % path)
	assert_eq(trigger.flag != null, flagged, "%s trigger flag visibility wrong" % path)
	if flagged:
		var flag := trigger.flag
		assert_not_null(flag, "%s trigger has no flag texture" % path)
		if flag != null:
			assert_almost_eq(float(flag.get_width()) / float(flag.get_height()), 4.0 / 3.0, 0.01,
				"%s trigger flag is not 4:3" % path)
	var label := trigger.get_parent().get_node("Label") as Control
	assert_true(label != null, "no nation label for %s" % path)
	if label != null and form.narrow():
		assert_lte(label.position.y + label.size.y, trigger.position.y + 0.5,
			"%s label did not sit above the trigger on narrow" % path)


func test_nation_rows_fit_and_keep_44_unit_controls() -> void:
	shell.ui_scale = 1.0
	shell.touch = false
	shell.size = DESK
	var draft := _edit()
	draft.write("identity/nation", "BIH")
	shell.wizard_flow.refresh()
	_assert_nation_row("identity/nation", "Bosnia and Herzegovina (BIH)")
	shell.wizard_flow.discard()
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		draft = _edit()
		draft.write("identity/nation", "BIH")
		shell.wizard_flow.refresh()
		_assert_nation_row("identity/nation", "Bosnia and Herzegovina (BIH)")
		CustomClubActions.go(draft, 6)
		shell.wizard_flow.refresh()
		draft.write("manager/nation", "BIH")
		shell.wizard_flow.refresh()
		_assert_nation_row("manager/nation", "Bosnia and Herzegovina (BIH)")
		CustomClubActions.go(draft, 4)
		draft.player = 0
		shell.wizard_flow.refresh()
		_assert_nation_row("players/0/nationality", "England (ENG)")
		draft.write("players/0/nationality", "Stateless")
		shell.wizard_flow.refresh()
		_assert_nation_row("players/0/nationality", "Stateless", false)
		shell.wizard_flow.discard()
	shell.touch = false
	shell.size = DESK


func test_step_one_shows_helper_lines_placeholders_and_wrapped_notes() -> void:
	var expected := {
		"identity/name": "Required. The club's full name, shown on club pages, news and honours.",
		"identity/short": "Required. A shorter name used in league tables, fixtures and headlines.",
		"identity/abbr": "Required. 2 to 4 capital letters, shown on the badge and in match scores.",
		"identity/nickname": "Optional. A friendly name used on club pages and in commentary.",
		"identity/city": "Optional. The home city shown on the club profile.",
		"identity/nation": "Required. The club's home country. It sets the default country and the name pool for about 70% of the squad when the squad is generated or regenerated.",
	}
	var order := ["identity/name", "identity/short", "identity/abbr", "identity/nickname",
		"identity/city", "identity/nation"]
	for setup in [[DESK, false], [Vector2(411, 914), true], [Vector2(913, 411), true]]:
		shell.size = setup[0] as Vector2
		shell.touch = bool(setup[1])
		var draft := _edit()
		draft.write("identity/nickname", "")
		draft.write("identity/city", "")
		shell.wizard_flow.refresh()
		var form := shell.wizard.form
		var rows := form.rows
		for path in order:
			var index := -1
			for i in range(rows.size()):
				if str((rows[i] as Dictionary).get("path", "")) == path:
					index = i
					break
			assert_true(index >= 0 and index + 1 < rows.size(), "no %s row" % path)
			if index < 0 or index + 1 >= rows.size():
				continue
			var field: Dictionary = rows[index]
			var note: Dictionary = rows[index + 1]
			var want_kind := "nation" if path == "identity/nation" else "text"
			assert_eq(str(field.get("kind", "")), want_kind, "%s kind wrong" % path)
			assert_eq(str(note.get("kind", "")), "note", "%s has no helper line" % path)
			assert_eq(str(note.get("label", "")), str(expected[path]), "%s helper copy wrong" % path)
			assert_eq(str(note.get("tone", "")), "dim", "%s helper tone wrong" % path)
			var want_placeholder := ""
			if path == "identity/nickname":
				want_placeholder = "Optional, e.g. The Wanderers"
			elif path == "identity/city":
				want_placeholder = "Optional, e.g. Bristol"
			assert_eq(str(field.get("placeholder", "")), want_placeholder,
				"%s placeholder wrong" % path)
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			if str(row.get("kind", "")) != "note":
				continue
			var holder := form._holders[i] as Control
			var note := holder.get_node("Note") as Label
			assert_gte(holder.size.y, _note_need(note.text, note.size.x) - 0.5,
				"step 1 note row is too short: %s" % note.text)
			assert_gte(note.size.y, _note_need(note.text, note.size.x) - 0.5,
				"step 1 note text is clipped: %s" % note.text)
			assert_lte(note.size.x, form.size.x + 0.5, "step 1 note is wider than the form")
		var panel := form.doors.get("edit:identity/nickname", null) as Control
		assert_true(panel != null, "no nickname field")
		if panel != null:
			var value := panel.get_node("Value") as Label
			assert_eq(value.text, "Optional, e.g. The Wanderers", "nickname placeholder missing")
			assert_eq(value.get_theme_color("font_color"), UiTheme.color(&"dim"),
				"nickname placeholder is not dim")
		var city_panel := form.doors.get("edit:identity/city", null) as Control
		if city_panel != null:
			assert_eq((city_panel.get_node("Value") as Label).text, "Optional, e.g. Bristol",
				"city placeholder missing")
		_tap("edit:identity/nickname")
		var focused := form.doors.get("edit:identity/nickname", null) as Control
		if focused != null:
			assert_ne((focused.get_node("Value") as Label).text, "Optional, e.g. The Wanderers",
				"nickname placeholder stayed while focused")
		assert_eq(str(draft.read("identity/nickname")), "", "a placeholder was stored")
		assert_eq(str(draft.read("identity/city")), "", "a placeholder was stored")
		shell.wizard_flow.discard()
	shell.touch = false
	shell.size = DESK


func test_nation_picker_opens_lists_caps_and_scrolls_to_selection() -> void:
	var draft := _edit()
	_tap("nation:identity/nation")
	var picker := shell.wizard.nation_picker
	assert_true(picker.visible, "picker overlay is hidden")
	assert_eq(draft.nation_open, "identity/nation", "trigger did not open the picker")
	assert_eq(draft.nation_query, "", "picker did not start with an empty query")
	assert_eq(picker.matched.size(), 169, "picker did not list the coded nations")
	assert_eq(str((picker.matched[0] as Dictionary).get("label", "")), "Afghanistan (AFG)",
		"first row label wrong")
	assert_eq(str((picker.matched[picker.matched.size() - 1] as Dictionary).get("label", "")),
		"Zimbabwe (ZIM)", "last row label wrong")
	var first_flag: Variant = (picker.matched[0] as Dictionary).get("flag", null)
	assert_not_null(first_flag as Texture2D, "picker rows lost their flag")
	var list := picker._list
	assert_eq(list.visible_rows(), 5, "picker did not cap at 5 visible rows")
	assert_eq(list.option_at(list.mark), "ENG", "picker did not start on the stored country")
	assert_eq(list.selected, list.mark, "stored country is not highlighted")
	assert_gt(list.scroll, 0.0, "current selection was not scrolled into view")
	assert_almost_eq(list.row_rect(list.mark).size.y, FloorListMetrics.row_h(false), 0.5,
		"desktop row height wrong")
	var mark_rect := list.row_rect(list.mark)
	assert_true(Rect2(list.position, list.size).grow(0.5).encloses(mark_rect),
		"stored row is outside the visible list")
	assert_eq(str(picker._list.options[list.mark]), "England (ENG)", "stored row label wrong")


func test_nation_picker_filters_by_name_and_code_with_no_match_state() -> void:
	var draft := _edit()
	_tap("nation:identity/nation")
	var picker := shell.wizard.nation_picker
	_type("united")
	assert_eq(draft.nation_query, "united", "query did not take the typed text")
	assert_eq(_matched_ids(picker), ["UAE", "USA"], "name substring filter wrong")
	assert_eq(str((picker.matched[0] as Dictionary).get("label", "")),
		"United Arab Emirates (UAE)", "filtered label wrong")
	assert_eq(picker.mark_id(), "UAE", "active row did not move to the first match")
	_type("zzz")
	assert_eq(_matched_ids(picker), [], "no-match filter kept rows")
	assert_eq(picker.mark_id(), "", "no-match state kept an active row")
	assert_eq(str(picker._list.options[0]), "No countries match \"unitedzzz\".",
		"no-match copy wrong")
	_key(KEY_ENTER)
	assert_eq(draft.nation_open, "identity/nation", "Enter closed the no-match picker")
	assert_eq(str(draft.read("identity/nation")), example["identity"]["nation"],
		"Enter changed the nation with no matches")
	for i in range(draft.nation_query.length()):
		_key(KEY_BACKSPACE)
	assert_eq(draft.nation_query, "", "Backspace did not clear the query")
	assert_eq(picker.matched.size(), 169, "clearing the query did not show all nations")
	assert_ne(picker.mark_id(), "", "clearing the query left no active row")
	_type("KOR")
	assert_eq(draft.nation_query, "KOR", "uppercase typing did not take the query")
	assert_eq(_matched_ids(picker), ["KOR"], "code prefix filter wrong")
	assert_eq(picker.mark_id(), "KOR", "code prefix mark wrong")
	assert_eq(str(picker._list.options[0]), "South Korea (KOR)", "code prefix label wrong")
	_type("a")
	assert_eq(_matched_ids(picker), [], "code prefix filter did not require a prefix")
	_key(KEY_ESCAPE)
	assert_eq(draft.nation_open, "", "Esc did not close the picker")


func test_nation_picker_choosing_writes_code_or_name_and_keeps_squad() -> void:
	var draft := _edit()
	var players := CustomClubSchema.canonical_text({"players": draft.club["players"]})
	_tap("nation:identity/nation")
	_type("germany")
	assert_eq(_matched_ids(shell.wizard.nation_picker), ["GER"], "filter did not find Germany")
	_tap("nation:pick:GER")
	assert_eq(str(draft.read("identity/nation")), "GER",
		"club pick did not write the 3-letter code")
	assert_eq(draft.nation_open, "", "choosing did not close the picker")
	assert_true(draft.dirty(), "choosing a nation did not dirty the draft")
	assert_eq(CustomClubSchema.canonical_text({"players": draft.club["players"]}), players,
		"changing the nation regenerated the squad")
	shell.wizard_flow.refresh()
	var trigger := shell.wizard.form.doors["nation:identity/nation"] as FloorSelect
	assert_eq(trigger.label_text(), "Germany (GER)", "trigger label did not update")
	assert_not_null(trigger.flag, "trigger lost its flag after choosing")
	assert_false(trigger.opened, "closed trigger stayed lit")
	_tap("step:6")
	_tap("nation:manager/nation")
	_type("ger")
	_tap("nation:pick:GER")
	assert_eq(str(draft.read("manager/nation")), "GER", "manager pick did not write the code")
	_tap("step:4")
	_tap("player:0")
	_tap("nation:players/0/nationality")
	_type("germany")
	_tap("nation:pick:Germany")
	assert_eq(str(draft.read("players/0/nationality")), "Germany",
		"player pick did not write the full name")
	assert_eq(draft.player, 0, "picking a player nation moved away from the inspector")


func test_nation_picker_keyboard_outside_click_and_pointer_rules() -> void:
	var draft := _edit()
	_tap("nation:identity/nation")
	var picker := shell.wizard.nation_picker
	_key(KEY_UP)
	assert_eq(picker.mark_id(), "SLV", "Up did not move above England")
	_key(KEY_DOWN)
	assert_eq(picker.mark_id(), "ENG", "Down did not return to England")
	_key(KEY_DOWN)
	assert_eq(picker.mark_id(), "EQG", "Down did not move below England")
	_key(KEY_ENTER)
	assert_eq(str(draft.read("identity/nation")), "EQG", "Enter did not choose the active country")
	assert_eq(draft.nation_open, "", "Enter did not close the picker")
	_tap("nation:identity/nation")
	_type("united")
	_key(KEY_UP)
	_key(KEY_UP)
	assert_eq(picker.mark_id(), "UAE", "Up did not stop at the first row")
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	assert_eq(picker.mark_id(), "USA", "Down did not stop at the last row")
	_tap("nation:identity/nation")
	assert_eq(draft.nation_open, "", "trigger tap did not close the picker")
	assert_eq(str(draft.read("identity/nation")), "EQG", "trigger close changed the nation")
	var form := shell.wizard.form
	var scroll_before := form.scroll
	_tap("nation:identity/nation")
	shell.click((shell.wizard.rail[2] as Control).get_global_rect().get_center())
	assert_eq(draft.nation_open, "", "outside click did not close the picker")
	assert_eq(draft.step, 0, "outside click activated the step rail")
	assert_eq(form.scroll, scroll_before, "outside click scrolled the form")
	_tap("nation:identity/nation")
	shell.click(_door("save").get_global_rect().get_center())
	assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT, "outside click hit SAVE CLUB")
	assert_eq(draft.nation_open, "", "outside click on SAVE CLUB did not close the picker")
	_tap("nation:identity/nation")
	var name_center := _door("edit:identity/name").get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	shell.handle_input(press, name_center)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(release, name_center)
	assert_eq(draft.nation_open, "", "outside press did not close the picker")
	assert_eq(draft.focus, "", "outside press focused the form behind")
	assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT, "outside press left the editor")
	_tap("nation:identity/nation")
	var row_index := -1
	var list := picker._list
	for i in range(list.options.size()):
		if list.row_rect(i) != Rect2() and i != list.mark:
			row_index = i
			break
	assert_true(row_index >= 0, "no alternate visible row for hover")
	if row_index >= 0:
		var at := picker.global_position + list.row_rect(row_index).get_center()
		shell.handle_input(InputEventMouseMotion.new(), at)
		assert_eq(picker.mark_id(), list.option_at(row_index),
			"pointer hover did not move the active row")


func test_nation_picker_scroll_routes_only_the_list() -> void:
	var draft := _edit()
	_tap("nation:identity/nation")
	var picker := shell.wizard.nation_picker
	var list := picker._list
	var form := shell.wizard.form
	var list_center := list.get_global_rect().get_center()
	form.scroll = 0.0
	var start := list.scroll
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	shell.handle_input(wheel, list_center)
	assert_gt(list.scroll, start, "wheel did not scroll the list")
	assert_eq(form.scroll, 0.0, "wheel scrolled the form behind")
	var before := list.scroll
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 1.0)
	shell.handle_input(pan, list_center)
	assert_gt(list.scroll, before, "pan did not scroll the list")
	assert_eq(form.scroll, 0.0, "pan scrolled the form behind")
	before = list.scroll
	var drag_index := -1
	for i in range(list.options.size()):
		if list.row_rect(i) != Rect2():
			drag_index = i
			break
	assert_true(drag_index >= 0, "no visible row for drag")
	if drag_index >= 0:
		var from := picker.global_position + list.row_rect(drag_index).get_center()
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		shell.handle_input(press, from)
		shell.handle_input(InputEventMouseMotion.new(), from - Vector2(0.0, 20.0))
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		shell.handle_input(release, from - Vector2(0.0, 20.0))
		assert_gt(list.scroll, before, "drag did not scroll the list")
		assert_eq(form.scroll, 0.0, "drag scrolled the form behind")
		assert_eq(draft.nation_open, "identity/nation", "drag chose a row")
		assert_eq(str(draft.read("identity/nation")), example["identity"]["nation"],
			"drag changed the stored nation")
	before = list.scroll
	for i in range(list.options.size()):
		if list.row_rect(i) != Rect2():
			drag_index = i
			break
	if drag_index >= 0:
		var from2 := picker.global_position + list.row_rect(drag_index).get_center()
		var press2 := InputEventMouseButton.new()
		press2.button_index = MOUSE_BUTTON_LEFT
		press2.pressed = true
		shell.handle_input(press2, from2)
		shell.handle_input(InputEventMouseMotion.new(), from2 - Vector2(0.0, 6.0))
		var release2 := InputEventMouseButton.new()
		release2.button_index = MOUSE_BUTTON_LEFT
		shell.handle_input(release2, from2 - Vector2(0.0, 6.0))
		assert_eq(draft.nation_open, "identity/nation", "6-unit drag chose a row")
		assert_gt(list.scroll, before, "6-unit drag did not scroll the list")


func test_nation_picker_fits_desktop_and_phone_viewports() -> void:
	for item in [[DESK, false], [Vector2(411, 914), true], [Vector2(913, 411), true]]:
		shell.touch = bool(item[1])
		shell.size = item[0] as Vector2
		var draft := _edit()
		_tap("nation:identity/nation")
		var picker := shell.wizard.nation_picker
		var vp: Vector2 = item[0] as Vector2
		var trigger := (shell.wizard.form.doors["nation:identity/nation"] as Control).get_global_rect()
		var fold := NationPickerModel.fold(vp, bool(item[1]))
		var rect := picker.rect
		assert_gte(rect.position.x, FloorListMetrics.EDGE_INSET - 0.5,
			"overlay crosses the left edge at %s" % vp)
		assert_lte(rect.end.x, vp.x - FloorListMetrics.EDGE_INSET + 0.5,
			"overlay crosses the right edge at %s" % vp)
		assert_gte(rect.position.y, NationPickerModel.TOP_FLOOR - 0.5,
			"overlay crosses the top floor at %s" % vp)
		assert_lte(rect.end.y, fold - FloorListMetrics.EDGE_INSET + 0.5,
			"overlay crosses the fold at %s" % vp)
		assert_lte(rect.end.y,
			ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 8.0 + 0.5,
			"overlay crosses the reserved bottom band at %s" % vp)
		assert_almost_eq(rect.size.x, minf(trigger.size.x, vp.x - 16.0), 0.5,
			"overlay width wrong at %s" % vp)
		assert_true(rect.end.y <= trigger.position.y + 0.5
			or rect.position.y >= trigger.end.y - 0.5,
			"overlay overlaps its trigger at %s" % vp)
		assert_gte(picker._list.visible_rows(), 1, "overlay showed no rows at %s" % vp)
		var mark_rect := picker._list.row_rect(picker._list.mark)
		if mark_rect != Rect2():
			assert_almost_eq(mark_rect.size.y, FloorListMetrics.row_h(bool(item[1])), 0.5,
				"row height wrong at %s" % vp)
		assert_eq(draft.nation_open, "identity/nation", "overlay failed to open at %s" % vp)
		shell.wizard_flow.discard()
	shell.touch = false
	shell.size = DESK


func test_nation_picker_sits_above_the_soft_keyboard_on_touch() -> void:
	var seen := {}
	SoftKeyboard.on_show = func(text: String, frame: Rect2, max_length: int) -> void:
		seen["text"] = text
		seen["frame"] = frame
		seen["max"] = max_length
	SoftKeyboard.on_hide = func() -> void:
		seen["hidden"] = true
	SoftKeyboard.on_shown = func() -> bool:
		return true
	SoftKeyboard.on_height = func() -> float:
		return 300.0
	shell.touch = true
	shell.size = Vector2(411, 914)
	var draft := _edit()
	_tap("nation:identity/nation")
	assert_eq(str(seen.get("text", "")), "", "soft keyboard did not open empty")
	assert_eq(int(seen.get("max", 0)), CustomClubDraft.MAX_TEXT, "soft keyboard limit wrong")
	var frame: Rect2 = seen.get("frame", Rect2())
	assert_eq(frame, SoftKeyboard.frame_of(shell.wizard.nation_picker.band_rect(),
		float(shell.ui_scale)), "soft keyboard frame is not the search band")
	_type("germany")
	var picker := shell.wizard.nation_picker
	var vp := Vector2(411, 914)
	assert_lte(picker.rect.end.y, vp.y - 300.0 - 12.0 - 8.0 + 0.5,
		"overlay crossed the soft keyboard")
	assert_lte(picker.rect.end.y,
		ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 8.0 + 0.5,
		"overlay crossed the bottom band")
	assert_eq(str(picker._list.options[0]), "Germany (GER)", "keyboard typing did not filter")
	assert_eq(str(seen.get("text", "")), "germany", "soft keyboard lost the query")
	seen.erase("hidden")
	_key(KEY_ESCAPE)
	assert_true(bool(seen.get("hidden", false)), "closing the picker kept the soft keyboard")
	assert_eq(draft.nation_open, "", "Esc did not close the picker")
	SoftKeyboard.on_show = Callable()
	SoftKeyboard.on_hide = Callable()
	SoftKeyboard.on_shown = Callable()
	SoftKeyboard.on_height = Callable()
	shell.touch = false
	shell.size = DESK


func test_nation_picker_closes_on_step_player_and_panel_changes() -> void:
	var draft := _edit()
	_tap("nation:identity/nation")
	CustomClubActions.go(draft, 1)
	assert_eq(draft.nation_open, "", "step change did not clear the picker")
	assert_eq(draft.nation_query, "", "step change kept the query")
	shell.wizard_flow.refresh()
	_tap("step:4")
	_tap("player:0")
	_tap("nation:players/0/nationality")
	CustomClubActions.apply(draft, shell.wizard.form.rows + shell.wizard.inspector_form.rows,
		"player:1")
	assert_eq(draft.nation_open, "", "player change did not clear the picker")
	shell.wizard_flow.refresh()
	_tap("step:0")
	_tap("nation:identity/nation")
	CustomClubActions.apply(draft, shell.wizard.form.rows + shell.wizard.inspector_form.rows,
		"colour:toggle:colours/primary")
	assert_eq(draft.nation_open, "", "opening the colour picker did not close the nation picker")
	assert_eq(draft.colour_open, "colours/primary", "colour picker did not open")
	shell.wizard_flow.refresh()
	_tap("nation:identity/nation")
	assert_eq(draft.colour_open, "", "opening the nation picker did not close the colour picker")
	CustomClubActions.go(draft, 6)
	shell.wizard_flow.refresh()
	_tap("nation:manager/nation")
	CustomClubActions.apply(draft, shell.wizard.form.rows + shell.wizard.inspector_form.rows,
		"date:toggle")
	assert_eq(draft.nation_open, "", "opening the date picker did not close the nation picker")
	assert_true(draft.date_open, "date picker did not open")
	shell.wizard_flow.refresh()
	_tap("nation:manager/nation")
	assert_false(draft.date_open, "opening the nation picker did not close the date picker")
	shell.wizard_flow.leave()
	assert_eq(draft.nation_open, "", "leaving the editor kept the picker open")


func test_nation_picker_state_is_ephemeral_and_not_dirty() -> void:
	var draft := _edit()
	var fingerprint := CustomClubSchema.fingerprint(draft.club)
	assert_false(draft.dirty(), "opening draft reads dirty")
	_tap("nation:identity/nation")
	assert_false(draft.dirty(), "opening the picker dirtied the draft")
	_type("ger")
	assert_false(draft.dirty(), "filtering the picker dirtied the draft")
	_key(KEY_BACKSPACE)
	assert_eq(CustomClubSchema.fingerprint(draft.club), fingerprint,
		"picker state entered the club JSON")
	_key(KEY_ESCAPE)
	assert_false(draft.club.has("nation_open"), "picker state was stored in the club")
	assert_false(draft.club.has("nation_query"), "picker query was stored in the club")
	assert_eq(draft.nation_open, "", "Esc left the picker open")
	assert_eq(draft.nation_query, "", "Esc left the query behind")
	assert_false(draft.dirty(), "closing the picker dirtied the draft")
	_tap("nation:identity/nation")
	assert_true(shell.wizard_flow.save(), "save failed while the picker was open")
	assert_eq(draft.nation_open, "", "save kept the picker open")
	assert_eq(draft.nation_query, "", "save kept the query")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "save did not finish")


func _date_picker() -> CustomClubDatePicker:
	var form := shell.wizard.form
	for i in range(form.rows.size()):
		if str((form.rows[i] as Dictionary).get("kind", "")) == "date":
			var holder := form._holders[i] as Control
			return holder.get_node("DatePicker") as CustomClubDatePicker
	return null


func _set_dob(text: String) -> void:
	shell.wizard_flow.draft.write("manager/date_of_birth", text)
	shell.wizard_flow.refresh()


func test_manager_date_picker_collapsed_readouts_and_no_mutation_on_open() -> void:
	var draft := _edit()
	_tap("step:6")
	var picker := _date_picker()
	assert_eq(picker._trigger_text.text, "12 Apr 1975  ·  Age 51")
	assert_eq(picker._trigger_arrow.text, "▾")
	_tap("date:toggle")
	assert_true(draft.date_open)
	assert_eq(draft.read("manager/date_of_birth"), "1975-04-12")
	picker = _date_picker()
	assert_eq(picker._trigger_arrow.text, "▴")
	assert_eq([picker.view_year, picker.view_month, picker.view_day], [1975, 4, 12])
	_tap("date:toggle")
	assert_false(draft.date_open)
	_set_dob("")
	picker = _date_picker()
	assert_eq(picker._trigger_text.text, "Not set")
	_tap("date:toggle")
	assert_eq(draft.read("manager/date_of_birth"), "", "opening mutated an empty date")
	picker = _date_picker()
	assert_eq([picker.view_year, picker.view_month, picker.view_day], [1978, 1, 1])
	_tap("date:done")
	_set_dob("1975-02-30")
	picker = _date_picker()
	assert_eq(picker._trigger_text.text, "1975-02-30")
	_tap("date:toggle")
	assert_eq(draft.read("manager/date_of_birth"), "1975-02-30",
		"opening mutated an invalid date")
	picker = _date_picker()
	assert_eq([picker.view_year, picker.view_month, picker.view_day], [1978, 1, 1])
	_tap("date:done")
	_set_dob("2012-03-10")
	_tap("date:toggle")
	assert_eq(draft.read("manager/date_of_birth"), "2012-03-10",
		"opening mutated an out-of-range date")
	picker = _date_picker()
	assert_eq([picker.view_year, picker.view_month, picker.view_day], [2012, 3, 10])


func test_manager_date_picker_selects_year_month_and_day_with_clamping() -> void:
	var draft := _edit()
	_tap("step:6")
	_tap("date:toggle")
	_tap("date:yminus10")
	assert_eq(draft.read("manager/date_of_birth"), "1965-04-12")
	_tap("date:yplus10")
	assert_eq(draft.read("manager/date_of_birth"), "1975-04-12")
	_tap("date:yprev")
	assert_eq(draft.read("manager/date_of_birth"), "1974-04-12")
	_tap("date:ynext")
	assert_eq(draft.read("manager/date_of_birth"), "1975-04-12")
	_set_dob("1978-01-31")
	_tap("date:mprev")
	assert_eq(draft.read("manager/date_of_birth"), "1978-12-31")
	_set_dob("1978-01-31")
	_tap("date:mnext")
	assert_eq(draft.read("manager/date_of_birth"), "1978-02-28")
	_set_dob("1976-01-31")
	_tap("date:mnext")
	assert_eq(draft.read("manager/date_of_birth"), "1976-02-29")
	_set_dob("1976-02-29")
	_tap("date:ynext")
	assert_eq(draft.read("manager/date_of_birth"), "1977-02-28")
	_set_dob("1978-02-10")
	_tap("date:day=20")
	assert_eq(draft.read("manager/date_of_birth"), "1978-02-20")
	assert_false((shell.wizard.form.doors as Dictionary).has("date:day=30"),
		"February offered a day 30 cell")


func test_manager_date_picker_year_typing_and_keyboard_navigation() -> void:
	var draft := _edit()
	_tap("step:6")
	_tap("date:toggle")
	_tap("date:year_focus")
	assert_true(draft.date_year_focus)
	assert_eq(draft.date_year_text, "1975")
	_type("1980")
	_key(KEY_ENTER)
	assert_eq(draft.read("manager/date_of_birth"), "1980-04-12")
	assert_false(draft.date_year_focus, "Enter kept the year box focused")
	assert_true(draft.date_open, "committing the year closed the picker")
	_tap("date:year_focus")
	_type("19")
	_key(KEY_ENTER)
	assert_eq(draft.read("manager/date_of_birth"), "1980-04-12",
		"an incomplete year committed")
	_tap("date:year_focus")
	_type("2100")
	_key(KEY_ENTER)
	assert_eq(draft.read("manager/date_of_birth"), "2008-04-12",
		"year typing did not clamp to the picker bounds")
	_tap("date:year_focus")
	_type("1999")
	_key(KEY_ESCAPE)
	assert_eq(draft.read("manager/date_of_birth"), "2008-04-12",
		"Esc committed the year edit")
	assert_false(draft.date_year_focus, "Esc did not blur the year box")
	assert_true(draft.date_open, "Esc in the year box closed the picker")
	_tap("date:done")
	_set_dob("1975-04-12")
	_tap("date:toggle")
	_key(KEY_RIGHT)
	assert_eq(draft.read("manager/date_of_birth"), "1975-04-13")
	assert_eq(draft.step, 6, "Right left Step 6 instead of stepping the day")
	_key(KEY_LEFT)
	assert_eq(draft.read("manager/date_of_birth"), "1975-04-12")
	_key(KEY_ESCAPE)
	assert_false(draft.date_open, "Esc did not close the open date picker")
	assert_eq(draft.step, 6)
	_tap("date:toggle")
	_key(KEY_ENTER)
	assert_false(draft.date_open, "Enter did not close the open date picker")


func test_manager_date_picker_saves_iso_and_fits_phone_viewports() -> void:
	var draft := _edit()
	_tap("step:6")
	var desk_form := shell.wizard.form
	assert_false(desk_form.narrow(), "1600x900 form unexpectedly narrow")
	var desk_picker := _date_picker()
	var desk_label := desk_picker.get_parent().get_node("Label") as Label
	assert_not_null(desk_label, "desktop date row lost its label")
	assert_eq(desk_label.text, "Date of birth")
	var desk_usable: float = desk_form.size.x \
		- (CustomClubFormLayout.SCROLL_GUTTER if desk_form.max_scroll() > 0.0 else 0.0)
	assert_almost_eq(desk_picker.position.x, desk_usable * CustomClubForm.LABEL_SHARE, 0.5,
		"desktop date picker is not in the control column")
	assert_almost_eq(desk_picker.size.x, desk_usable * (1.0 - CustomClubForm.LABEL_SHARE),
		0.5, "desktop date picker is not control-column width")
	assert_almost_eq(desk_label.size.y, CustomClubForm.ROW_H, 0.5,
		"desktop date label is not row height")
	assert_lte(desk_label.get_global_rect().end.x,
		desk_picker.get_global_rect().position.x + 0.5, "desktop date label overlaps its control")
	_tap("date:toggle")
	desk_picker = _date_picker()
	var desk_card := desk_picker.get_node("Picker") as Control
	assert_almost_eq(desk_card.size.x, desk_usable * (1.0 - CustomClubForm.LABEL_SHARE),
		0.5, "desktop picker card is not control-column width")
	var desk_day := (desk_form.doors["date:day=1"] as Control).get_global_rect()
	assert_gte(desk_day.size.x, 44.0, "desktop day cell is too narrow")
	assert_almost_eq(desk_day.size.y, 44.0, 0.5, "desktop day cell height is not 44")
	_tap("date:day=20")
	_tap("date:done")
	_tap("save")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		CustomClubStore.path_for(str(example["id"]))))
	assert_eq(str(stored["manager"]["date_of_birth"]), "1975-04-20")
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		var phone_draft := _edit()
		CustomClubActions.go(phone_draft, 6)
		shell.wizard_flow.refresh()
		var phone_form := shell.wizard.form
		var phone_picker := _date_picker()
		var phone_label := phone_picker.get_parent().get_node("Label") as Label
		assert_not_null(phone_label, "phone date row lost its label at %s" % vp)
		assert_eq(phone_label.text, "Date of birth")
		if phone_form.narrow():
			assert_lte(phone_label.get_global_rect().end.y,
				phone_picker.get_global_rect().position.y + 0.5,
				"phone date label is not above its control at %s" % vp)
		else:
			assert_lte(phone_label.get_global_rect().end.x,
				phone_picker.get_global_rect().position.x + 0.5,
				"landscape date label overlaps its control at %s" % vp)
		_tap("date:toggle")
		var form := shell.wizard.form
		var design: Vector2 = shell.design_vp()
		for id in form.doors.keys():
			if not str(id).begins_with("date:"):
				continue
			var r: Rect2 = (form.doors[id] as Control).get_global_rect()
			assert_gte(r.size.y, 43.5, "%s is under the tap floor at %s" % [str(id), vp])
			assert_gte(r.position.x, -0.5, "%s starts off-screen at %s" % [str(id), vp])
			assert_lte(r.end.x, design.x + 0.5, "%s runs off the right at %s" % [str(id), vp])
			if vp.x == 411.0 and str(id).begins_with("date:day="):
				assert_gte(r.size.x, 44.0, "a day cell is too narrow at %s: %.1f" % [vp, r.size.x])
		if form.max_scroll() > 0.0:
			form.scroll_by(-1.0e7)
			_key(KEY_DOWN)
			assert_gt(form.scroll, 0.0, "the open picker could not scroll at %s" % vp)
		shell.wizard_flow.discard()


func test_save_returns_to_list_with_confirmation_banner_that_dismisses() -> void:
	for item in [[DESK, false], [Vector2(411, 914), true]]:
		shell.ui_scale = 1.0
		shell.touch = bool(item[1])
		shell.size = item[0]
		TestScratch.clear(folder)
		CustomClubStore.write(example)
		_edit()
		_goto(8)
		_tap("save")
		assert_eq(shell.screen, AppShell.SCREEN_CLUBS,
			"save did not return to the list at %s" % item[0])
		var screen := shell.clubs
		var expected := "✓ Saved \"Redwood Athletic\""
		assert_eq(screen.banner_text, expected, "banner text at %s" % item[0])
		assert_true(screen._banner.visible, "banner hidden at %s" % item[0])
		assert_eq(screen._banner_text.text, expected, "banner label at %s" % item[0])
		assert_gte(screen._banner.size.y, 44.0, "banner under 44 tall at %s" % item[0])
		var close_rect := screen._banner_close.get_global_rect()
		assert_gte(close_rect.size.y, 43.5, "banner close under 44 tall at %s" % item[0])
		assert_gte(close_rect.size.x, 43.5, "banner close under 44 wide at %s" % item[0])
		assert_true(screen._banner.get_global_rect().encloses(close_rect),
			"banner close escaped the banner at %s" % item[0])
		assert_gte(screen.body_rect().position.y, screen._banner.get_global_rect().end.y,
			"the banner overlaps the list body at %s" % item[0])
		assert_eq(screen.button_at(close_rect.get_center()), "banner:dismiss",
			"banner close hit missed at %s" % item[0])
		var card := ""
		for id in screen.doors.keys():
			if str(id).begins_with("edit:"):
				card = str(id)
		assert_true(card != "", "no club card after save at %s" % item[0])
		assert_eq(screen.button_at(screen.rect_for(card).get_center()), card,
			"the banner blocked the list at %s" % item[0])
		var body_y := screen.body_rect().position.y
		shell.click(close_rect.get_center())
		assert_eq(screen.banner_text, "", "dismiss kept the banner text at %s" % item[0])
		assert_false(screen._banner.visible, "dismiss kept the banner visible at %s" % item[0])
		assert_lt(screen.body_rect().position.y, body_y,
			"dismiss did not move the list up at %s" % item[0])
		assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "dismiss left the list at %s" % item[0])


func test_header_save_returns_to_list_and_actions_clear_the_banner() -> void:
	TestScratch.clear(folder)
	CustomClubStore.write(example)
	_edit()
	_tap("step:3")
	_tap("save")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "header save did not return to the list")
	var screen := shell.clubs
	assert_true(screen._banner.visible, "header save showed no banner")
	var dup := ""
	for id in screen.doors.keys():
		if str(id).begins_with("dup:"):
			dup = str(id)
	assert_true(dup != "", "no duplicate action")
	shell.click(screen.rect_for(dup).get_center())
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "duplicate left the list")
	assert_eq(screen.banner_text, "", "an action kept the banner")
	assert_false(screen._banner.visible, "an action kept the banner visible")
	assert_eq(CustomClubStore.list()["clubs"].size(), 2, "duplicate did not add a copy")


func test_save_write_failure_keeps_editor_and_shows_error_until_edit_or_step_change() -> void:
	var blocked := TestScratch.file("blocked_club_write.txt")
	var out := FileAccess.open(blocked, FileAccess.WRITE)
	out.store_string("x")
	out.close()
	for item in [[DESK, false], [Vector2(411, 914), true]]:
		shell.ui_scale = 1.0
		shell.touch = bool(item[1])
		shell.size = item[0]
		TestScratch.clear(folder)
		CustomClubStore.write(example)
		var draft := _edit()
		draft.write("identity/nickname", "Kept Edits")
		CustomClubStore.dir = blocked
		_tap("save")
		CustomClubStore.dir = folder
		assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT,
			"write failure closed the editor at %s" % item[0])
		assert_eq(shell.wizard_flow.draft, draft, "write failure lost the draft at %s" % item[0])
		assert_eq(draft.read("identity/nickname"), "Kept Edits",
			"write failure lost edits at %s" % item[0])
		assert_true(draft.save_error.begins_with("Could not save: "),
			"save error missing at %s: %s" % [item[0], draft.save_error])
		assert_eq(shell.wizard._status.text, draft.save_error,
			"pane status did not mirror error at %s" % item[0])
		assert_eq(shell.wizard.form.scroll, 0.0,
			"the error form is not scrolled to the top at %s" % item[0])
		var rows := shell.wizard.form.rows
		assert_eq(str((rows[1] as Dictionary).get("kind", "")), "note",
			"no error row after the step head at %s" % item[0])
		assert_eq(str((rows[1] as Dictionary).get("label", "")), draft.save_error,
			"error row text wrong at %s" % item[0])
		assert_eq(str((rows[1] as Dictionary).get("tone", "")), "danger",
			"error row is not red at %s" % item[0])
		var error_rect := (shell.wizard.form._holders[1] as Control).get_global_rect()
		assert_true(shell.wizard.form.get_global_rect().encloses(error_rect),
			"the error is clipped at %s" % item[0])
		_tap("edit:identity/nickname")
		_type("X")
		assert_eq(draft.save_error, "", "editing kept the save error at %s" % item[0])
		assert_false(_has_note("Could not save"), "editing kept the error row at %s" % item[0])
		_key(KEY_ENTER)
		CustomClubStore.dir = blocked
		_tap("save")
		CustomClubStore.dir = folder
		assert_true(draft.save_error != "", "second failure left no error at %s" % item[0])
		_goto(1)
		assert_eq(draft.save_error, "", "switching steps kept the save error at %s" % item[0])
		assert_false(_has_note("Could not save"), "the stale error row stayed at %s" % item[0])
		_goto(8)
		if bool(item[1]):
			assert_false(shell.wizard._pane.visible,
				"club preview pane should hide on narrow Review")
		CustomClubStore.dir = blocked
		_tap("save")
		CustomClubStore.dir = folder
		assert_false(shell.wizard._next.visible,
			"review footer reappeared on write failure at %s" % item[0])
		assert_true(draft.save_error.begins_with("Could not save: "),
			"review write failure left no error at %s" % item[0])
		assert_eq(shell.wizard.form.scroll, 0.0,
			"the Review error form is not scrolled to the top at %s" % item[0])
		assert_true(shell.wizard.form.get_global_rect().encloses(
			(shell.wizard.form._holders[1] as Control).get_global_rect()),
			"the Review error is clipped at %s" % item[0])
		_goto(7)
		assert_eq(draft.save_error, "", "leaving Review kept the save error at %s" % item[0])
		_tap("back")
		shell.confirm.press("confirm")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked))


func test_write_failure_shows_red_error_on_the_squad_player_inspector() -> void:
	var blocked := TestScratch.file("blocked_club_write_inspector.txt")
	var out := FileAccess.open(blocked, FileAccess.WRITE)
	out.store_string("x")
	out.close()
	for item in [[DESK, false], [Vector2(913, 411), true], [Vector2(411, 914), true]]:
		shell.ui_scale = 1.0
		shell.touch = bool(item[1])
		shell.size = item[0]
		TestScratch.clear(folder)
		CustomClubStore.write(example)
		var draft := _edit()
		_goto(4)
		var wizard := shell.wizard
		_tap("player:0")
		assert_eq(draft.player, 0, "player row did not open at %s" % item[0])
		wizard.inspector_form.scroll_by(120.0)
		CustomClubStore.dir = blocked
		_tap("save")
		CustomClubStore.dir = folder
		assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT,
			"write failure closed the editor at %s" % item[0])
		if bool(item[1]):
			assert_true(wizard.inspector_form.visible,
				"phone inspector hidden after failure at %s" % item[0])
			assert_false(wizard.form.visible,
				"phone roster shown over the failed inspector at %s" % item[0])
		assert_almost_eq(wizard.inspector_form.scroll, 0.0, 0.01,
			"inspector not scrolled to the top at %s" % item[0])
		var rows := wizard.inspector_form.rows
		assert_eq(str((rows[1] as Dictionary).get("kind", "")), "note",
			"no inspector error row at %s" % item[0])
		assert_eq(str((rows[1] as Dictionary).get("label", "")), draft.save_error,
			"inspector error text wrong at %s" % item[0])
		assert_eq(str((rows[1] as Dictionary).get("tone", "")), "danger",
			"inspector error row is not red at %s" % item[0])
		var error_rect := (wizard.inspector_form._holders[1] as Control).get_global_rect()
		assert_true(wizard.inspector_form.get_global_rect().encloses(error_rect),
			"the inspector error is clipped at %s" % item[0])
		if wizard._pane.visible:
			assert_eq(wizard._status.text, draft.save_error,
				"pane status did not mirror error at %s" % item[0])
		_tap("edit:players/0/name")
		_type("X")
		assert_eq(draft.save_error, "", "editing the player kept the error at %s" % item[0])
		assert_false((wizard.inspector_form.rows as Array).any(
			func(raw): return str((raw as Dictionary).get("label", "")).begins_with(
				"Could not save")), "editing the player kept the error row at %s" % item[0])
		_key(KEY_ENTER)
		CustomClubStore.dir = blocked
		_tap("save")
		CustomClubStore.dir = folder
		assert_true(draft.save_error != "", "second failure left no error at %s" % item[0])
		_goto(1)
		assert_eq(draft.save_error, "", "switching steps kept the error at %s" % item[0])
		_tap("back")
		shell.confirm.press("confirm")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked))


func test_review_keeps_only_top_right_save_and_hides_inert_footer() -> void:
	for item in [[DESK, false], [Vector2(913, 411), true], [Vector2(411, 914), true],
			[Vector2(400, 820), true]]:
		shell.touch = bool(item[1])
		shell.size = item[0]
		shell.ui_scale = 1.0
		TestScratch.clear(folder)
		CustomClubStore.write(example)
		var draft := _edit()
		assert_true(shell.wizard._next.visible, "step 1 footer hidden at %s" % item[0])
		assert_false(shell.wizard._next.disabled, "step 1 footer disabled at %s" % item[0])
		assert_eq(shell.wizard._next.text, "NEXT STEP  ›", "step 1 footer at %s" % item[0])
		assert_eq(shell.wizard.button_at(shell.wizard._next.get_global_rect().get_center()),
			"next", "step 1 footer hit at %s" % item[0])
		assert_true(shell.wizard._prev.disabled, "step 1 prev enabled at %s" % item[0])
		assert_true(shell.wizard._save.visible, "step 1 header save hidden at %s" % item[0])
		assert_eq(shell.wizard._save.text, "SAVE CLUB", "step 1 header save text at %s" % item[0])
		_goto(7)
		var prev_rect: Rect2 = shell.wizard._prev.get_global_rect()
		var next_rect: Rect2 = shell.wizard._next.get_global_rect()
		shell.wizard.set_mouse(next_rect.get_center())
		assert_true(shell.wizard._next.hover, "step 8 footer did not hover at %s" % item[0])
		_tap("next")
		assert_eq(draft.step, 8, "next from step 8 did not reach review at %s" % item[0])
		assert_true(shell.wizard._save.visible, "review header save hidden at %s" % item[0])
		assert_false(shell.wizard._save.disabled, "review header save disabled at %s" % item[0])
		assert_almost_eq(shell.wizard._save.modulate.a, 1.0, 0.001,
			"review header save dimmed at %s" % item[0])
		assert_eq(shell.wizard._save.text, "SAVE CLUB", "review header save text at %s" % item[0])
		assert_false(shell.wizard._next.visible, "review footer stayed visible at %s" % item[0])
		assert_eq(shell.wizard._next.text, "NEXT STEP  ›",
			"review footer was relabelled at %s" % item[0])
		assert_false(shell.wizard._next.hover, "review footer kept hover at %s" % item[0])
		assert_true(shell.wizard._prev.visible, "review prev hidden at %s" % item[0])
		assert_false(shell.wizard._prev.disabled, "review prev disabled at %s" % item[0])
		assert_eq(shell.wizard._prev.get_global_rect(), prev_rect,
			"review prev moved or resized at %s" % item[0])
		for probe in [next_rect.get_center(), next_rect.position + Vector2(2.0, 2.0),
				next_rect.end - Vector2(2.0, 2.0)]:
			var hit := shell.wizard.button_at(probe)
			assert_ne(hit, "next", "hidden review footer hit as next at %s" % item[0])
			assert_ne(hit, "save_foot", "hidden review footer hit as save_foot at %s" % item[0])
		var has_save := false
		var has_prev := false
		for entry in shell.wizard.all_doors():
			var door_id := str(entry["id"])
			assert_ne(entry["node"], shell.wizard._next,
				"hidden review footer stayed in all_doors at %s" % item[0])
			assert_ne(door_id, "next", "next stayed in all_doors on review at %s" % item[0])
			assert_ne(door_id, "save_foot", "save_foot in all_doors on review at %s" % item[0])
			if door_id == "save" and entry["node"] == shell.wizard._save:
				has_save = true
			if door_id == "prev" and entry["node"] == shell.wizard._prev:
				has_prev = true
		assert_true(has_save, "header save missing from all_doors at %s" % item[0])
		assert_true(has_prev, "prev missing from all_doors at %s" % item[0])
		shell.wizard.set_mouse(next_rect.get_center())
		assert_false(shell.wizard._next.hover, "hidden review footer hovered at %s" % item[0])
		assert_false(shell.wizard_flow.press("save_foot"),
			"save_foot alias still worked at %s" % item[0])
		assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT,
			"save_foot left the editor at %s" % item[0])
		var row_save := false
		for raw in shell.wizard.form.rows:
			if str((raw as Dictionary).get("id", "")) == "save":
				row_save = true
		assert_false(row_save, "the review still has an in-form save row")
		_key(KEY_RIGHT)
		assert_eq(draft.step, 8, "Right arrow moved past review at %s" % item[0])
		assert_eq(shell.screen, AppShell.SCREEN_CLUB_EDIT,
			"Right arrow on review left the editor at %s" % item[0])
		assert_false(shell.wizard._next.visible,
			"Right arrow showed review footer at %s" % item[0])
		draft.write("identity/abbr", "X")
		shell.wizard_flow.refresh()
		assert_true(shell.wizard._save.disabled, "header save stayed live with errors")
		assert_almost_eq(shell.wizard._save.modulate.a, 0.45, 0.001,
			"header save was not dimmed with errors at %s" % item[0])
		assert_false(shell.wizard._next.visible,
			"review footer appeared with errors at %s" % item[0])
		for entry in shell.wizard.all_doors():
			var door_id := str(entry["id"])
			assert_ne(door_id, "save", "disabled header save stayed in all_doors")
			assert_ne(door_id, "next", "hidden footer stayed in all_doors with errors")
			assert_ne(door_id, "save_foot", "save_foot appeared in all_doors with errors")
		draft.write("identity/abbr", str(example["identity"]["abbr"]))
		shell.wizard_flow.refresh()
		assert_false(shell.wizard._save.disabled,
			"header save stayed disabled after fixing errors")
		assert_almost_eq(shell.wizard._save.modulate.a, 1.0, 0.001,
			"header save stayed dimmed after fixing errors at %s" % item[0])
		assert_false(shell.wizard._next.visible,
			"review footer appeared after fixing errors at %s" % item[0])
		_key(KEY_LEFT)
		assert_eq(draft.step, 7, "Left arrow did not return to step 8 at %s" % item[0])
		assert_true(shell.wizard._next.visible, "footer did not return on step 8 at %s" % item[0])
		assert_false(shell.wizard._next.disabled, "footer stayed disabled on step 8 at %s" % item[0])
		assert_eq(shell.wizard._next.text, "NEXT STEP  ›", "step 8 footer text at %s" % item[0])
		assert_eq(shell.wizard.button_at(shell.wizard._next.get_global_rect().get_center()),
			"next", "step 8 footer hit at %s" % item[0])
		_tap("next")
		_tap("save")
		assert_eq(shell.screen, AppShell.SCREEN_CLUBS,
			"header save did not return to list at %s" % item[0])
		assert_true(shell.clubs._banner.visible,
			"header save showed no banner at %s" % item[0])
		assert_eq(shell.clubs.banner_text, "✓ Saved \"Redwood Athletic\"",
			"header save banner text at %s" % item[0])


func test_squad_add_player_is_randomized_valid_and_opens_with_default_locks() -> void:
	var draft := _edit()
	_tap("step:4")
	var seed_before := int(draft.read("squad_seed"))
	var count: int = draft.club["players"].size()
	_tap("act:add")
	var index: int = draft.club["players"].size() - 1
	assert_eq(index, count, "ADD PLAYER did not append")
	var row: Dictionary = draft.club["players"][index]
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	assert_ne(str(row["name"]), "New Player", "ADD PLAYER kept the placeholder")
	assert_eq(str(row["pos"]), FCRatings.position_for(str(row["role"])), "pos missed role")
	var card := FCRatings.card(row["subs"], str(row["role"]),
		int((row["extras"] as Dictionary).get("international_reputation", 1)))
	assert_eq(int(row["ovr"]), int(card["ovr"]), "new player overall missed its card")
	assert_between(int(row["age"]), 18, 34, "new player age outside 18 to 34")
	var strength := CustomClubStature.strength(str(draft.club["stature"]))
	assert_between(int(row["ovr"]), clampi(strength - 4, 40, 94),
		clampi(strength + 4, 40, 94), "new player overall outside the stature band")
	assert_true(CustomClubPlayerOps.locked(draft, "number"), "Shirt was not locked by default")
	assert_false(CustomClubPlayerOps.locked(draft, "name"), "Name locked by default")
	for key in FCRatings.sub_stat_keys():
		assert_false(CustomClubPlayerOps.locked(draft, str(key)),
			"%s locked by default" % str(key))
	assert_eq(int(draft.read("squad_seed")), seed_before, "ADD PLAYER changed squad_seed")
	assert_true(draft.squad_customized, "ADD PLAYER did not mark customized")
	var insp := shell.wizard.inspector_form
	assert_true((insp.doors["act:lock:number"] as CustomClubLockToggle).locked,
		"Shirt lock toggle is not closed")
	assert_false((insp.doors["act:lock:name"] as CustomClubLockToggle).locked,
		"Name lock toggle is closed")
	var names := {}
	var numbers := {}
	for i in range(draft.club["players"].size()):
		var other: Dictionary = draft.club["players"][i]
		if i != index:
			names[str(other["name"])] = true
			numbers[int(other["number"])] = true
	assert_false(names.has(str(row["name"])), "new player duplicated a squad name")
	assert_false(numbers.has(int(row["number"])), "new player duplicated a shirt number")


func test_squad_lock_toggles_are_pure_and_reset_on_lifecycle() -> void:
	var draft := _edit()
	_tap("step:4")
	_tap("player:0")
	var insp := shell.wizard.inspector_form
	var base := "players/0/"
	for key in ["name", "number", "role", "age", "nationality", "height", "ovr"]:
		var toggle := insp.doors.get("act:lock:" + key, null) as CustomClubLockToggle
		assert_not_null(toggle, "no lock toggle for %s" % key)
		if toggle != null:
			assert_gte(toggle.size.x, 43.5, "%s lock toggle is not 44 wide" % key)
			assert_gte(toggle.size.y, 43.5, "%s lock toggle is not 44 tall" % key)
	var shirt := insp.doors["act:lock:number"] as CustomClubLockToggle
	assert_true(shirt.locked, "Shirt did not start locked")
	assert_true((shirt.get_node("ShackleLeft") as Control).visible,
		"locked padlock is missing its closed shackle")
	var name_toggle := insp.doors["act:lock:name"] as CustomClubLockToggle
	assert_false(name_toggle.locked, "Name did not start unlocked")
	assert_false((name_toggle.get_node("ShackleLeft") as Control).visible,
		"unlocked padlock drew a closed shackle")
	var snapshot: Dictionary = (draft.club["players"][0] as Dictionary).duplicate(true)
	var fingerprint := CustomClubSchema.fingerprint(draft.club)
	_tap("act:lock:name")
	assert_true(CustomClubPlayerOps.locked(draft, "name"), "Name lock did not flip")
	assert_eq(CustomClubSchema.fingerprint(draft.club), fingerprint,
		"a lock toggle changed the club")
	assert_eq(draft.club["players"][0], snapshot, "a lock toggle changed the player")
	assert_false(draft.dirty(), "a lock toggle dirtied the draft")
	var old_age := int(draft.read(base + "age"))
	_tap("inc:%sage" % base)
	assert_ne(int(draft.read(base + "age")), old_age, "a locked Age disabled its stepper")
	_tap("act:subs")
	assert_true(insp.doors.has("act:lock:acceleration"), "no sub-stat lock toggle")
	_tap("act:lock:acceleration")
	assert_true(CustomClubPlayerOps.locked(draft, "acceleration"),
		"sub-stat lock did not flip")
	_tap("act:subs")
	_tap("act:subs")
	assert_true(CustomClubPlayerOps.locked(draft, "name"), "locks reset across Edit sub-stats")
	assert_true(CustomClubPlayerOps.locked(draft, "acceleration"),
		"sub-stat locks reset across Edit sub-stats")
	_tap("player:1")
	_tap("player:0")
	assert_true(CustomClubPlayerOps.locked(draft, "number"), "switch lost the Shirt default")
	assert_false(CustomClubPlayerOps.locked(draft, "name"), "switch kept the Name lock")
	assert_false(CustomClubPlayerOps.locked(draft, "acceleration"),
		"switch kept the sub-stat lock")
	_tap("act:lock:name")
	_tap("act:close")
	_tap("player:0")
	assert_false(CustomClubPlayerOps.locked(draft, "name"), "closing kept a lock")
	_tap("act:lock:name")
	_tap("step:3")
	_tap("step:4")
	_tap("player:0")
	assert_false(CustomClubPlayerOps.locked(draft, "name"), "leaving Step 5 kept a lock")
	_tap("act:lock:name")
	_tap("act:regen")
	assert_true(CustomClubPlayerOps.locked(draft, "number"), "REGENERATE dropped Shirt lock")
	assert_false(CustomClubPlayerOps.locked(draft, "name"), "REGENERATE kept a lock")
	_tap("player:0")
	_tap("act:lock:name")
	_tap("save")
	assert_eq(shell.screen, AppShell.SCREEN_CLUBS, "save did not return to the list")
	var text := FileAccess.get_file_as_string(
		CustomClubStore.path_for(str(example["id"])))
	assert_false(text.contains("lock_state") or text.contains("\"locks\"")
		or text.contains("\"locked\""), "lock state entered the saved club JSON")


func test_squad_randomize_rerolls_unlocked_fields_and_preserves_locks() -> void:
	var draft := _edit()
	_tap("step:4")
	_tap("player:3")
	var insp := shell.wizard.inspector_form
	var seed_before := int(draft.read("squad_seed"))
	var before: Dictionary = (draft.club["players"][3] as Dictionary).duplicate(true)
	for key in ["name", "age", "role", "height"]:
		_tap("act:lock:" + key)
	var fingerprint := CustomClubSchema.fingerprint(draft.club)
	_tap("act:randomize")
	var after: Dictionary = draft.club["players"][3]
	assert_eq(draft.player, 3, "RANDOMIZE closed the inspector")
	assert_eq(int(draft.read("squad_seed")), seed_before, "RANDOMIZE changed squad_seed")
	assert_true(draft.squad_customized, "RANDOMIZE did not mark the squad customized")
	assert_true(draft.dirty(), "RANDOMIZE did not dirty the draft")
	assert_ne(CustomClubSchema.fingerprint(draft.club), fingerprint,
		"RANDOMIZE changed nothing")
	for field in ["name", "role"]:
		assert_eq(str(after[field]), str(before[field]), "locked %s changed" % field)
	for field in ["number", "age", "height"]:
		assert_eq(int(after[field]), int(before[field]), "locked %s changed" % field)
	assert_eq(str(after["date_of_birth"]), str(before["date_of_birth"]),
		"locked Age changed the date of birth")
	assert_true(after["subs"] != before["subs"]
		or int(after["ovr"]) != int(before["ovr"])
		or str(after["nationality"]) != str(before["nationality"]),
		"RANDOMIZE left every unlocked field unchanged")
	var card := FCRatings.card(after["subs"], str(after["role"]),
		int((after["extras"] as Dictionary).get("international_reputation", 1)))
	assert_eq(int(after["ovr"]), int(card["ovr"]), "RANDOMIZE overall missed its card")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	var locked_number := int(before["number"])
	assert_eq(int(after["number"]), locked_number, "default locked Shirt changed")
	_tap("act:subs")
	_tap("act:lock:finishing")
	var before2: Dictionary = (draft.club["players"][3] as Dictionary).duplicate(true)
	_tap("act:randomize")
	var after2: Dictionary = draft.club["players"][3]
	assert_ne(after2, before2, "RANDOMIZE with a locked sub-stat changed nothing")
	assert_eq(int((after2["subs"] as Dictionary)["finishing"]),
		int((before2["subs"] as Dictionary)["finishing"]), "locked sub-stat changed")
	assert_eq(str(after2["name"]), str(before["name"]), "locked Name changed on re-roll")
	assert_eq(int(after2["age"]), int(before["age"]), "locked Age changed on re-roll")
	assert_true(insp.doors.has("act:lock:finishing"),
		"inspector lost its sub-stat lock after RANDOMIZE")


func test_squad_randomize_sub_stats_and_all_locked_disabled_states() -> void:
	var draft := _edit()
	_tap("step:4")
	_tap("player:4")
	var insp := shell.wizard.inspector_form
	assert_false(insp.doors.has("act:randomize_subs"),
		"RANDOMIZE SUB-STATS showed while Edit sub-stats was off")
	_tap("act:subs")
	assert_true(insp.doors.has("act:randomize_subs"),
		"RANDOMIZE SUB-STATS missing with Edit sub-stats on")
	var seed_before := int(draft.read("squad_seed"))
	var before: Dictionary = (draft.club["players"][4] as Dictionary).duplicate(true)
	_tap("act:randomize_subs")
	var after: Dictionary = draft.club["players"][4]
	assert_eq(int(draft.read("squad_seed")), seed_before,
		"RANDOMIZE SUB-STATS changed squad_seed")
	assert_true(draft.squad_customized, "RANDOMIZE SUB-STATS did not mark customized")
	for field in ["id", "name", "role", "nationality", "date_of_birth", "pos"]:
		assert_eq(str(after[field]), str(before[field]),
			"RANDOMIZE SUB-STATS changed %s" % field)
	for field in ["number", "age", "height"]:
		assert_eq(int(after[field]), int(before[field]),
			"RANDOMIZE SUB-STATS changed %s" % field)
	assert_ne(after["subs"], before["subs"], "RANDOMIZE SUB-STATS changed nothing")
	assert_eq(int(after["ovr"]), int(before["ovr"]),
		"RANDOMIZE SUB-STATS moved the overall")
	var card := FCRatings.card(after["subs"], str(after["role"]),
		int((after["extras"] as Dictionary).get("international_reputation", 1)))
	assert_eq(int(after["ovr"]), int(card["ovr"]), "SUB-STATS overall missed its card")
	var before_extras: Dictionary = before["extras"]
	var after_extras: Dictionary = after["extras"]
	if before_extras.has("potential"):
		assert_between(int(after_extras["potential"]), int(after["ovr"]), 94,
			"potential left the overall to 94 range")
	else:
		assert_false(after_extras.has("potential"), "sub-stats-only added a potential")
	for key in FCRatings.sub_stat_keys():
		_tap("act:lock:" + str(key))
	insp = shell.wizard.inspector_form
	var sub_door := insp.doors["act:randomize_subs"] as Button
	assert_true(sub_door.disabled, "RANDOMIZE SUB-STATS stayed enabled with all subs locked")
	var snapshot: Dictionary = (draft.club["players"][4] as Dictionary).duplicate(true)
	shell.click(sub_door.get_global_rect().get_center())
	assert_eq(draft.club["players"][4], snapshot, "a disabled sub-stat roll changed the player")
	for key in ["name", "role", "age", "nationality", "height", "ovr"]:
		_tap("act:lock:" + key)
	insp = shell.wizard.inspector_form
	var roll_door := insp.doors["act:randomize"] as Button
	assert_true(roll_door.disabled, "RANDOMIZE stayed enabled with every lock on")
	shell.click(roll_door.get_global_rect().get_center())
	assert_eq(draft.club["players"][4], snapshot, "a disabled RANDOMIZE changed the player")
	_tap("act:lock:name")
	assert_false((insp.doors["act:randomize"] as Button).disabled,
		"RANDOMIZE stayed disabled after unlocking a field")


func test_squad_inspector_lock_rows_match_desktop_and_360_phone_layouts() -> void:
	_edit()
	_tap("step:4")
	_tap("player:0")
	var insp := shell.wizard.inspector_form
	var order: Array = []
	for raw in insp.rows:
		var row: Dictionary = raw
		var id := ""
		if row.has("lock"):
			id = str((row["lock"] as Dictionary).get("id", ""))
		elif str(row.get("kind", "")) in ["action", "toggle"]:
			id = str(row.get("id", ""))
		if id != "":
			order.append(id)
	assert_lt(order.find("act:lock:ovr"), order.find("act:randomize"),
		"RANDOMIZE sits before the core fields")
	assert_lt(order.find("act:randomize"), order.find("act:subs"),
		"RANDOMIZE sits after Edit sub-stats")
	assert_lt(order.find("act:subs"), order.find("act:remove"),
		"REMOVE PLAYER moved")
	assert_eq((insp.doors["act:randomize"] as DoorButton).role, DoorButton.PLAIN,
		"RANDOMIZE is not the plain style")
	assert_eq((insp.doors["act:remove"] as DoorButton).role, DoorButton.DANGER,
		"REMOVE PLAYER lost its danger style")
	_tap("act:subs")
	order.clear()
	for raw in insp.rows:
		var row: Dictionary = raw
		var id := ""
		if row.has("lock"):
			id = str((row["lock"] as Dictionary).get("id", ""))
		elif str(row.get("kind", "")) in ["action", "toggle"]:
			id = str(row.get("id", ""))
		if id != "":
			order.append(id)
	assert_lt(order.find("act:subs"), order.find("act:randomize_subs"),
		"RANDOMIZE SUB-STATS sits above Edit sub-stats")
	assert_lt(order.find("act:randomize_subs"), order.find("act:lock:acceleration"),
		"RANDOMIZE SUB-STATS sits after the first sub-stat row")
	assert_lt(order.find("act:lock:finishing"), order.find("act:remove"),
		"REMOVE PLAYER moved above the sub-stats")
	for key in ["name", "number", "role", "age", "nationality", "height", "ovr"]:
		var holder := _lock_holder(insp, "act:lock:" + key)
		assert_not_null(holder, "no desktop holder for %s" % key)
		if holder == null:
			continue
		var lock_node := holder.get_node("Lock") as Control
		assert_almost_eq(lock_node.position.x + lock_node.size.x, holder.size.x, 0.5,
			"%s lock is not at the right edge" % key)
		assert_gte((holder.get_node("Field") as Control).size.x, 139.5,
			"%s desktop field is under 140" % key)
	shell.touch = true
	shell.size = Vector2(360, 800)
	shell.nav.relayout()
	var phone := _edit()
	CustomClubActions.go(phone, 4)
	shell.wizard_flow.refresh()
	_tap("player:0")
	var phone_insp := shell.wizard.inspector_form
	assert_lte(phone_insp.size.x, 296.5, "360 phone form is wider than 296")
	_tap("act:subs")
	for raw in phone_insp.rows:
		var row: Dictionary = raw
		if not row.has("lock"):
			continue
		var holder := _lock_holder(phone_insp,
			str((row["lock"] as Dictionary).get("id", "")))
		assert_not_null(holder, "no phone holder for %s" % str(row.get("label", "")))
		if holder == null:
			continue
		var lock_node := holder.get_node("Lock") as Control
		assert_gte(lock_node.size.x, 43.5, "%s phone lock is under 44 wide" % str(row.get("label", "")))
		assert_gte(lock_node.size.y, 43.5, "%s phone lock is under 44 tall" % str(row.get("label", "")))
		assert_lte(lock_node.position.x + lock_node.size.x, holder.size.x + 0.5,
			"%s phone lock overflows the row" % str(row.get("label", "")))
		if str(row.get("kind", "")) in ["stepper", "cycle"]:
			var less := holder.get_node("Less") as Control
			var more := holder.get_node("More") as Control
			var field := holder.get_node("Field") as Control
			assert_gte(field.size.x,
				139.5 - (CustomClubFormLayout.SCROLL_GUTTER
					if phone_insp.max_scroll() > 0.0 else 0.0),
				"%s phone field is under the scaled floor at 360" % str(row.get("label", "")))
			assert_lte(less.position.x + less.size.x, field.position.x + 0.5,
				"%s phone minus overlaps the field" % str(row.get("label", "")))
			assert_lte(field.position.x + field.size.x, more.position.x + 0.5,
				"%s phone field overlaps plus" % str(row.get("label", "")))
			assert_lte(more.position.x + more.size.x, lock_node.position.x + 0.5,
				"%s phone plus overlaps the lock" % str(row.get("label", "")))
		assert_gte((phone_insp.doors["act:randomize"] as Control).size.y, 43.5,
			"RANDOMIZE hit target is under 44 on phone")
	phone.write("identity/name", "dirty phone")
	shell.wizard_flow.discard()


func _lock_holder(insp: CustomClubForm, door_id: String) -> Control:
	for i in range(insp.rows.size()):
		var row: Dictionary = insp.rows[i]
		if row.has("lock") and str((row["lock"] as Dictionary).get("id", "")) == door_id:
			return insp._holders[i] as Control
	return null


func test_custom_club_form_scripts_stay_within_the_line_budget() -> void:
	for path in ["res://scripts/ui/custom_club_form.gd",
			"res://scripts/ui/custom_club_form_parts.gd"]:
		var lines := FileAccess.get_file_as_string(path).split("\n").size()
		assert_lte(lines, 400, "%s has %d lines" % [path, lines])
