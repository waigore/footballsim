extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const PHONE_PORTRAIT := Vector2(411, 914)
const TABLET := Vector2(1024, 600)
const VIEWPORTS := [DESKTOP, PHONE, PHONE_PORTRAIT, TABLET]

var sheet: ConfirmSheet = null

func before_all() -> void:
	sheet = ConfirmSheet.new()
	add_child(sheet)

func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func _open(vp: Vector2, touch: bool = false) -> void:
	sheet.open("QUIT FOOTBALL SIM?", "The game will close.", "QUIT", "CANCEL", vp, touch)


func test_the_sheet_is_hidden_until_it_is_opened() -> void:
	assert_false(sheet.visible, "the sheet started visible")
	assert_eq(sheet.button_at(Vector2(100, 100)), "", "a hidden sheet answered a hit")
	assert_true(sheet.rect_for("confirm").size == Vector2.ZERO, "a hidden sheet kept a door rect")


func test_both_doors_are_hittable_and_meet_the_tap_floor() -> void:
	for vp in VIEWPORTS:
		_open(vp)
		for id in ["confirm", "cancel"]:
			var rect: Rect2 = sheet.rect_for(id)
			assert_gte(rect.size.y, 44.0, "the %s door is too short at %s" % [id, vp])
			assert_true(Rect2(Vector2.ZERO, vp).encloses(rect),
				"the %s door left the screen at %s" % [id, vp])
			assert_eq(sheet.button_at(rect.get_center()), id,
				"the %s door did not hit at %s" % [id, vp])


func test_the_doors_sit_on_the_theme_and_do_not_overlap() -> void:
	for vp in VIEWPORTS:
		_open(vp)
		var ok: Rect2 = sheet.rect_for("confirm")
		var no: Rect2 = sheet.rect_for("cancel")
		assert_false(ok.intersects(no), "the doors overlap at %s" % vp)
		assert_true(ok.end.x <= no.position.x or no.end.x <= ok.position.x,
			"the doors share a column at %s" % vp)


func test_a_press_outside_the_doors_is_not_a_door() -> void:
	for vp in VIEWPORTS:
		_open(vp)
		assert_eq(sheet.button_at(Vector2(2.0, vp.y - 2.0)), "", "the scrim answered at %s" % vp)
		assert_eq(sheet.button_at(Vector2.ZERO), "", "the corner answered at %s" % vp)


func test_the_sheet_scales_with_the_viewport() -> void:
	_open(DESKTOP)
	var wide: Rect2 = sheet.rect_for("confirm")
	_open(PHONE_PORTRAIT)
	var narrow: Rect2 = sheet.rect_for("cancel")
	assert_lt(narrow.size.x, wide.size.x, "a portrait phone kept the desktop door width")
	assert_gte(narrow.size.x, 44.0, "a portrait phone crushed the door")


func test_hover_lights_only_the_picked_door() -> void:
	_open(DESKTOP)
	sheet.set_mouse(sheet.rect_for("confirm").get_center())
	assert_true(sheet._ok.hover, "the confirm door did not light")
	assert_false(sheet._no.hover, "the cancel door lit with the confirm")
	sheet.set_mouse(sheet.rect_for("cancel").get_center())
	assert_true(sheet._no.hover, "the cancel door did not light")
	assert_false(sheet._ok.hover, "the confirm door stayed lit")


func test_the_plain_door_swaps_its_style_on_hover() -> void:
	_open(DESKTOP)
	sheet.set_mouse(Vector2.ZERO)
	var rest := (sheet._no.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	sheet.set_mouse(sheet.rect_for("cancel").get_center())
	var lit := (sheet._no.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	assert_false(is_equal_approx(rest.r, lit.r), "hovering the cancel door left its resting fill")
	sheet.set_mouse(Vector2.ZERO)
	var back := (sheet._no.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	assert_true(is_equal_approx(rest.r, back.r), "leaving the cancel door did not restore its fill")


func test_the_danger_door_darkens_under_the_pointer() -> void:
	_open(DESKTOP)
	sheet.set_mouse(Vector2.ZERO)
	var rest := (sheet._ok.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	sheet.set_mouse(sheet.rect_for("confirm").get_center())
	var lit := (sheet._ok.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	assert_lt(lit.v, rest.v, "the danger door did not darken on hover")


func test_the_cancel_door_emits_cancelled() -> void:
	var fired := {"confirm": 0, "cancel": 0}
	var on_confirm := func() -> void: fired["confirm"] += 1
	var on_cancel := func() -> void: fired["cancel"] += 1
	sheet.confirmed.connect(on_confirm)
	sheet.cancelled.connect(on_cancel)
	_open(DESKTOP)
	sheet.press("cancel")
	assert_eq(int(fired["cancel"]), 1, "the cancel door did not emit")
	assert_eq(int(fired["confirm"]), 0, "the cancel door emitted confirm")
	sheet.press("confirm")
	assert_eq(int(fired["confirm"]), 1, "the confirm door did not emit")
	sheet.confirmed.disconnect(on_confirm)
	sheet.cancelled.disconnect(on_cancel)


func test_a_press_on_empty_space_emits_nothing() -> void:
	var fired := {"confirm": 0, "cancel": 0}
	var on_confirm := func() -> void: fired["confirm"] += 1
	var on_cancel := func() -> void: fired["cancel"] += 1
	sheet.confirmed.connect(on_confirm)
	sheet.cancelled.connect(on_cancel)
	_open(DESKTOP)
	sheet.press("")
	assert_eq(int(fired["confirm"]), 0, "empty space confirmed")
	assert_eq(int(fired["cancel"]), 0, "empty space cancelled")
	sheet.confirmed.disconnect(on_confirm)
	sheet.cancelled.disconnect(on_cancel)


func test_a_fresh_sheet_centers_its_panel_inside_the_viewport() -> void:
	var fresh := ConfirmSheet.new()
	add_child(fresh)
	for vp in VIEWPORTS:
		fresh.open("FORCE THE TRANSFER?", "The seller accepts and the war closes.",
			"FORCE", "CANCEL", vp, true)
		var panel: Rect2 = fresh._panel.get_global_rect()
		assert_true(Rect2(Vector2.ZERO, vp).encloses(panel),
			"the confirmation panel opened outside the viewport at %s" % vp)
		assert_almost_eq(panel.get_center().x, vp.x * 0.5, 0.5,
			"the confirmation panel was not centered across %s" % vp)
		assert_almost_eq(panel.get_center().y, vp.y * 0.5, 0.5,
			"the confirmation panel was not centered down %s" % vp)
		for id in ["confirm", "cancel"]:
			assert_true(Rect2(Vector2.ZERO, vp).encloses(fresh.rect_for(id)),
				"a fresh sheet put the %s door off the screen at %s" % [id, vp])
	fresh.queue_free()


func test_the_sheet_has_no_hint_line_and_shrinks_to_fit() -> void:
	for vp in VIEWPORTS:
		_open(vp)
		assert_null(sheet.find_child("Hint", true, false),
			"the dialog kept a key legend at %s" % vp)
		assert_null(sheet.find_child("Spacer", true, false),
			"the dialog kept a blank spacer at %s" % vp)
		assert_null(sheet.find_child("StatusBar", true, false),
			"the dialog grew a status bar at %s" % vp)
		var panel_h: float = sheet._panel.custom_minimum_size.y
		assert_lt(panel_h, 188.0, "the dialog kept its old blank height at %s" % vp)
	_open(DESKTOP)
	var short_h: float = sheet._panel.custom_minimum_size.y
	sheet.open("QUIT FOOTBALL SIM?",
		"A much longer warning line that wraps across the dialog width and needs a "
		+ "second and third row so the sheet has to grow for the body text.",
		"QUIT", "CANCEL", DESKTOP, true)
	assert_gt(sheet._panel.custom_minimum_size.y, short_h,
		"the dialog did not grow for a wrapped body")
	_open(DESKTOP)
	assert_lte(sheet._panel.custom_minimum_size.y, short_h,
		"the dialog did not shrink back with its text")


func test_the_confirm_door_starts_focused_with_a_gold_ring() -> void:
	_open(DESKTOP)
	assert_eq(sheet.focused(), "confirm", "the danger door was not the default")
	var ok := sheet._ok.get_theme_stylebox("normal") as StyleBoxFlat
	var no := sheet._no.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(ok.border_width_top >= DoorButton.RING_W, "the focused door drew no ring")
	assert_eq(ok.border_color, UiTheme.color(&"gold"), "the ring left the gold ink")
	assert_lt(no.border_width_top, DoorButton.RING_W, "the plain door carried the ring too")
	sheet.toggle_focus()
	assert_eq(sheet.focused(), "cancel", "the focus did not move to cancel")
	var moved := sheet._no.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(moved.border_width_top >= DoorButton.RING_W, "the moved focus drew no ring")
	assert_lt((sheet._ok.get_theme_stylebox("normal") as StyleBoxFlat).border_width_top,
		DoorButton.RING_W, "the danger door kept a stale ring")
	sheet.close()
	assert_false(sheet._ok.focused or sheet._no.focused, "a closed sheet kept a ring")


func test_hover_keeps_the_enter_ring_on_the_focused_door() -> void:
	_open(DESKTOP)
	sheet.set_mouse(sheet.rect_for("cancel").get_center())
	assert_eq(sheet.focused(), "confirm", "hovering moved the Enter focus")
	assert_true(sheet._ok.focused and not sheet._no.focused,
		"the focus ring moved with the pointer")
	var lit := sheet._no.get_theme_stylebox("normal") as StyleBoxFlat
	assert_lt(lit.border_width_top, DoorButton.RING_W,
		"the hovered cancel door drew the focus ring")


func test_closing_puts_the_sheet_away() -> void:
	_open(DESKTOP)
	sheet.close()
	assert_false(sheet.visible, "close left the sheet up")
	assert_eq(sheet.button_at(sheet.rect_for("confirm").get_center()), "",
		"a closed sheet still answered a door")


func test_the_labels_carry_the_theme_roles() -> void:
	_open(DESKTOP)
	assert_eq(sheet._title_label.theme_type_variation,
		UiTypography.TYPE_OF[ConfirmSheet.TITLE_ROLE],
		"the title left its theme role")
	assert_eq(sheet._body_label.theme_type_variation,
		UiTypography.TYPE_OF[ConfirmSheet.BODY_ROLE],
		"the body left its theme role")
	assert_eq(sheet._ok.text, "QUIT", "the confirm label did not read the argument")
	assert_eq(sheet._no.text, "CANCEL", "the cancel label did not read the argument")
	assert_eq(sheet._body_label.text, "The game will close.", "the body did not read the argument")
