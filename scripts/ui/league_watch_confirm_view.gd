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
const TITLE_SIZE := &"title"
const BODY_SIZE := &"body"
const OPTION_MAX := 3
const TITLE_TEXT := "STOP WATCHING?"
const CONFIRM_TEXT := "CONFIRM"
const CANCEL_TEXT := "CANCEL"


static func row_height(touch: bool) -> float:
	var pitch := ChromeRhythm.pitch(ROW_H, UiTypography.font(TickButton.LABEL_SIZE),
		TickButton.LABEL_SIZE, 6.0)
	return UiChrome.tap_h(pitch, touch)


static func door_height(touch: bool) -> float:
	var pitch := ChromeRhythm.pitch(DOOR_H, UiTypography.font(&"label"), &"label", 6.0)
	return UiChrome.tap_h(pitch, touch)


static func title_min_height() -> float:
	return ChromeRhythm.pitch(TITLE_H, UiTypography.font(TITLE_SIZE), TITLE_SIZE, 0.0)


static func body_min_height() -> float:
	return ChromeRhythm.pitch(BODY_H, UiTypography.font(BODY_SIZE), BODY_SIZE, 0.0)


static func title_height(text: String, width: float) -> float:
	return maxf(title_min_height(), text_height(text, TITLE_SIZE, width))


static func body_height(text: String, width: float) -> float:
	return maxf(body_min_height(), text_height(text, BODY_SIZE, width))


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

	var title := _label("Title", TITLE_SIZE, title_min_height(), false)
	rows.add_child(title)
	var body := _label("Body", BODY_SIZE, body_min_height(), true)
	rows.add_child(body)

	var option_box := VBoxContainer.new()
	option_box.name = "Options"
	option_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option_box.add_theme_constant_override("separation", int(ROW_GAP))
	rows.add_child(option_box)
	var options: Array = []
	var row_base := row_height(false)
	for i in range(OPTION_MAX):
		var option := TickButton.new()
		option.custom_minimum_size = Vector2(0.0, row_base)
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

	return {"scrim": scrim, "center": center, "panel": panel, "title": title,
		"body": body, "option_box": option_box, "options": options,
		"ok": ok, "no": no}


static func _label(node_name: String, role: StringName, height: float,
		wrap: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	UiTypography.apply(label, role)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = not wrap
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.custom_minimum_size = Vector2(0.0, height)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _door() -> DoorButton:
	var door := DoorButton.new()
	door.custom_minimum_size = Vector2(0.0, door_height(false))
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


static func text_height(text: String, role: StringName, width: float) -> float:
	if text == "":
		return 0.0
	var font: Font = UiTypography.font(role)
	if font == null:
		return float(UiTypography.size(role)) * 1.4
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
		maxf(width, 1.0), UiTypography.size(role))
	return ceilf(measured.y)
