class_name LeagueWatchConfirmView
extends RefCounted

const WIDE := 520.0
const EDGE := 24.0
const PAD_TOP := 18.0
const PAD_BOTTOM := 14.0
const ACCENT_H := 3.0
const GAP := 10
const ROW_H := 44.0
const ROW_GAP := 8.0
const DOOR_H := 44.0
const TITLE_H := 30.0
const BODY_H := 16.0
const HINT_H := 14.0
const TITLE_SIZE := 24
const BODY_SIZE := 11
const HINT_SIZE := 10
const TITLE_ROLE := &"Band"
const BODY_ROLE := &"Dim"
const HINT_ROLE := &"Caption"
const OPTION_MAX := 3
const TITLE_TEXT := "STOP WATCHING?"
const CONFIRM_TEXT := "CONFIRM"
const CANCEL_TEXT := "CANCEL"
const HINT_DESKTOP := "↑/↓ MOVE · ENTER SELECT · ESC CANCEL"
const HINT_TOUCH := "TAP A CHOICE, THEN CONFIRM"


static func build(sheet: Control) -> Dictionary:
	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = UiTheme.color(&"scrim")
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(scrim)
	scrim.set_anchors_preset(Control.PRESET_TOP_LEFT)

	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(center)
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)

	var panel := PanelContainer.new()
	panel.name = "Sheet"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	var sheet_box := UiTheme.box(&"Panel", &"sheet")
	if sheet_box != null:
		sheet_box.content_margin_left = 0.0
		sheet_box.content_margin_top = 0.0
		sheet_box.content_margin_right = 0.0
		sheet_box.content_margin_bottom = 0.0
		panel.add_theme_stylebox_override("panel", sheet_box)

	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 0)
	panel.add_child(stack)

	var accent := ColorRect.new()
	accent.name = "Accent"
	accent.color = UiTheme.color(&"gold")
	accent.custom_minimum_size = Vector2(0.0, ACCENT_H)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(accent)

	var pad := MarginContainer.new()
	pad.name = "Pad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", int(EDGE))
	pad.add_theme_constant_override("margin_right", int(EDGE))
	pad.add_theme_constant_override("margin_top", int(PAD_TOP))
	pad.add_theme_constant_override("margin_bottom", int(PAD_BOTTOM))
	stack.add_child(pad)

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", GAP)
	pad.add_child(rows)

	var title := _label("Title", TITLE_ROLE, TITLE_SIZE, TITLE_H, false)
	rows.add_child(title)
	var body := _label("Body", BODY_ROLE, BODY_SIZE, BODY_H, true)
	rows.add_child(body)

	var option_box := VBoxContainer.new()
	option_box.name = "Options"
	option_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option_box.add_theme_constant_override("separation", int(ROW_GAP))
	rows.add_child(option_box)
	var options: Array = []
	for i in range(OPTION_MAX):
		var option := TickButton.new()
		option.custom_minimum_size = Vector2(0.0, ROW_H)
		option.visible = false
		option_box.add_child(option)
		options.append(option)

	var doors := HBoxContainer.new()
	doors.name = "Doors"
	doors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	doors.add_theme_constant_override("separation", GAP)
	rows.add_child(doors)
	var ok := _door()
	var no := _door()
	ok.setup(CONFIRM_TEXT, DoorButton.DANGER)
	no.setup(CANCEL_TEXT, DoorButton.PLAIN)
	doors.add_child(ok)
	doors.add_child(no)

	var hint := _label("Hint", HINT_ROLE, HINT_SIZE, HINT_H, true)
	rows.add_child(hint)

	return {"scrim": scrim, "center": center, "panel": panel, "title": title,
		"body": body, "option_box": option_box, "options": options,
		"ok": ok, "no": no, "hint": hint}


static func _label(node_name: String, role: StringName, px: int, height: float,
		wrap: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = role
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = not wrap
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.custom_minimum_size = Vector2(0.0, height)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	return label


static func _door() -> DoorButton:
	var door := DoorButton.new()
	door.custom_minimum_size = Vector2(0.0, DOOR_H)
	return door


static func body(fixture_label: String, sides: Array, chosen: Dictionary) -> String:
	if sides.size() == 2:
		var chosen_ids: Array = []
		for side in sides:
			var cid := str((side as Dictionary).get("id", ""))
			if bool(chosen.get(cid, false)):
				chosen_ids.append(cid)
		if chosen_ids.size() == 1:
			for side in sides:
				var cid := str((side as Dictionary).get("id", ""))
				if cid == str(chosen_ids[0]):
					continue
				if bool((side as Dictionary).get("watch", true)):
					return "%s — %s still prefers Watch, so this match stays Watch." % [
						fixture_label, str((side as Dictionary).get("abbr", cid))]
	return "%s — choose how far this goes." % fixture_label


static func hint(touch: bool) -> String:
	return HINT_TOUCH if touch else HINT_DESKTOP


static func text_height(text: String, role: StringName, px: int, width: float) -> float:
	if text == "":
		return 0.0
	var font := UiTheme.font(role)
	if font == null:
		return float(ChromeDensity.read_size(px)) * 1.4
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
		maxf(width, 1.0), ChromeDensity.read_size(px))
	return ceilf(measured.y)
