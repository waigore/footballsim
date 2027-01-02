class_name CustomClubFormParts
extends RefCounted


static func slider_value(holder: Control, row: Dictionary) -> void:
	var value := caption(holder, "Value", str(row["value"]), &"text", &"body")
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	value.clip_text = false
	slider_ends(holder, row)


static func slider_ends(holder: Control, row: Dictionary) -> void:
	if str(row.get("low_text", "")) == "" and str(row.get("high_text", "")) == "":
		return
	var low := caption(holder, "LowEnd", str(row.get("low_text", "")), &"dim", &"meta")
	low.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	low.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var high := caption(holder, "HighEnd", str(row.get("high_text", "")), &"dim", &"meta")
	high.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	high.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING


static func caption(holder: Control, node_name: String, text: String, tone: StringName,
		role: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTypography.apply(label, role)
	label.add_theme_color_override("font_color", UiTheme.color(tone))
	if tone == &"gold":
		label.add_theme_font_override("font", UiTheme.bold())
	holder.add_child(label)
	return label


static func nudge(holder: Control, doors: Dictionary, node_name: String, text: String,
		id: String) -> void:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.set_compact(true)
	holder.add_child(door)
	doors[id] = door


static func field(holder: Control, doors: Dictionary, row: Dictionary, id: String) -> void:
	var focused := bool(row.get("focused", false))
	var panel := Panel.new()
	panel.name = "Field"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := UiTheme.box(&"Panel", &"panel")
	if base != null:
		var box := base.duplicate() as StyleBoxFlat
		box.set_border_width_all(2 if focused else 1)
		box.border_color = UiTheme.color(&"gold") if focused else UiTheme.color(&"border")
		panel.add_theme_stylebox_override("panel", box)
	holder.add_child(panel)
	if row.has("swatch"):
		var chip := ColorRect.new()
		chip.name = "Swatch"
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.color = Color.from_string(str(row["swatch"]), UiTheme.color(&"dim"))
		panel.add_child(chip)
	var raw: String = str(row.get("value", ""))
	var shown: String = raw + ("▏" if focused else "")
	var tone: StringName = &"text"
	if not focused and raw == "" and str(row.get("placeholder", "")) != "":
		shown = str(row["placeholder"])
		tone = &"dim"
	var value := caption(panel, "Value", shown, tone, &"lead")
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.set_meta("edit_shown", shown)
	panel.set_meta("edit_focused", focused)
	if id != "":
		doors[id] = panel
