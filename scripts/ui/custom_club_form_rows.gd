class_name CustomClubFormRows
extends RefCounted

const ROW_H := 44.0
const GAP := 8.0
const LABEL_SHARE := 0.34
const CAPTION_H := 22.0
const SEG_MIN := 116.0
const END_H := 18.0
const TONES := {&"danger": &"danger", &"ok": &"live", &"dim": &"dim", &"text": &"text"}
const LABELLED := ["text", "cycle", "stepper", "slider", "toggle", "info", "colour", "nation"]


static func caption_h() -> float:
	return maxf(CAPTION_H, ceilf(ChromeRhythm.box_h(UiTheme.medium(), &"body")))


static func fill(holder: Control, form: Control, doors: Dictionary, sliders: Dictionary,
		row: Dictionary) -> void:
	if row.has("lock"):
		CustomClubLockParts.attach(holder, form, row)
	var kind := str(row.get("kind", ""))
	var path := str(row.get("path", ""))
	if kind == "head":
		CustomClubFormParts.caption(holder, "Head", str(row["label"]), &"gold", &"lead")
		return
	if kind == "note":
		var line := CustomClubFormParts.caption(holder, "Note", "",
			TONES.get(row.get("tone"), &"dim"), &"meta")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		line.clip_text = false
		line.set_meta("wrap_text", str(row["label"]))
		line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return
	if fill_special(holder, form, row):
		return
	if LABELLED.has(kind) or kind == "segments":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", &"body")
	if kind == "text":
		CustomClubFormParts.field(holder, doors, row, "edit:" + path)
	elif kind == "cycle" or kind == "stepper":
		var verbs: Array = ["prev", "next"] if kind == "cycle" else ["dec", "inc"]
		CustomClubFormParts.nudge(holder, doors, "Less", "‹" if kind == "cycle" else "−",
			"%s:%s" % [verbs[0], path])
		var tap: String = "edit:" + path if bool(row.get("editable", false)) else \
			("%s:%s" % [verbs[1], path] if kind == "cycle" else "")
		CustomClubFormParts.field(holder, doors, row, tap)
		CustomClubFormParts.nudge(holder, doors, "More", "›" if kind == "cycle" else "+",
			"%s:%s" % [verbs[1], path])
	elif kind == "slider":
		var bar := VolumeSlider.new()
		bar.name = "Bar"
		bar.set_value(float(row["unit"]))
		holder.add_child(bar)
		sliders[path] = bar
		CustomClubFormParts.slider_value(holder, row)
	elif kind == "toggle":
		var switch := SwitchButton.new()
		switch.name = "Switch"
		switch.set_on(bool(row["on"]))
		holder.add_child(switch)
		doors[str(row["id"])] = switch
	elif kind == "info":
		var info_line := CustomClubFormParts.caption(holder, "Value", "", &"text", &"body")
		info_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		info_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		info_line.set_meta("wrap_text", str(row["value"]))
	elif kind == "segments":
		for i in range(row["options"].size()):
			var spec: Dictionary = row["options"][i]
			var seg := SegmentButton.new()
			seg.name = "Seg%d" % i
			seg.setup(str(spec["label"]), bool(spec["chosen"]))
			holder.add_child(seg)
			doors[str(spec["id"])] = seg
	elif kind == "player":
		var pick := SegmentButton.new()
		pick.name = "Pick"
		pick.setup(str(row["label"]), bool(row["chosen"]))
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		holder.add_child(pick)
		doors[str(row["id"])] = pick
	elif kind == "action":
		var door := DoorButton.new()
		door.name = "Action"
		door.setup(str(row["label"]), DoorButton.DANGER if bool(row.get("danger", false)) \
			else DoorButton.PLAIN)
		UiTypography.apply(door, &"body")
		if bool(row.get("disabled", false)):
			door.disabled = true
			door.modulate.a = 0.45
		holder.add_child(door)
		doors[str(row["id"])] = door


static func fill_special(holder: Control, form: Control, row: Dictionary) -> bool:
	var kind := str(row.get("kind", ""))
	if kind == "date":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", &"body")
		var picker := CustomClubDatePicker.new()
		holder.add_child(picker)
		picker.configure(form, row)
		return true
	if kind == "nation":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", &"body")
		var trigger := FloorSelect.new()
		trigger.name = "Field"
		var code := str(row.get("flag", ""))
		trigger.set_options([str(row.get("text", ""))], 0,
			EntityLabel.flag(code) if code != "" else null)
		trigger.set_open(bool(row.get("open", false)))
		holder.add_child(trigger)
		form.doors["nation:" + str(row.get("path", ""))] = trigger
		return true
	if kind == "colour":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", &"body")
		var colour_picker := ColourPickerPanel.new()
		holder.add_child(colour_picker)
		colour_picker.configure(form, row)
		return true
	if kind == "away_kit":
		_kit_row(holder, form, row)
		return true
	if kind == "summary":
		CustomClubFormParts.caption(holder, "Value", str(row.get("value", "")), &"text", &"body")
		return true
	if kind == "actions_row":
		var options: Array = row.get("options", [])
		for i in range(options.size()):
			var spec: Dictionary = options[i]
			var door := DoorButton.new()
			door.name = "Act%d" % i
			door.setup(str(spec["label"]), DoorButton.DANGER if bool(spec.get("danger", false)) \
				else DoorButton.PLAIN)
			UiTypography.apply(door, &"body")
			holder.add_child(door)
			form.doors[str(spec["id"])] = door
		return true
	if kind == "filter_row":
		var options: Array = row.get("options", [])
		for i in range(options.size()):
			var spec: Dictionary = options[i]
			var seg := SegmentButton.new()
			seg.name = "Chip%d" % i
			seg.setup(str(spec["label"]), bool(spec["chosen"]))
			holder.add_child(seg)
			form.doors[str(spec["id"])] = seg
		return true
	if kind == "column_header":
		var columns: Array = row.get("columns", [])
		for i in range(columns.size()):
			var col: Dictionary = columns[i]
			var door := _column_door(col, i)
			holder.add_child(door)
			form.doors[str(col["id"])] = door
		return true
	if kind == "player_row":
		var pick := CustomClubSquadRow.new()
		pick.name = "Pick"
		pick.setup(row.get("cells", []) as Array, bool(row.get("chosen", false)))
		holder.add_child(pick)
		form.doors[str(row["id"])] = pick
		return true
	if kind == "inspector_bar":
		_inspector_bar(holder, form, row)
		return true
	return false


static func _inspector_bar(holder: Control, form: Control, row: Dictionary) -> void:
	holder.set_meta("mobile", bool(row.get("mobile", false)))
	var title := CustomClubFormParts.caption(holder, "Title", str(row.get("title", "")),
		&"gold", &"lead")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var close := DoorButton.new()
	close.name = "Close"
	close.setup(str(row.get("label", "CLOSE")), DoorButton.PLAIN)
	UiTypography.apply(close, &"meta")
	close.clip_text = true
	holder.add_child(close)
	form.doors[str(row["id"])] = close


static func _column_door(col: Dictionary, i: int) -> DoorButton:
	var door := DoorButton.new()
	door.name = "Col%d" % i
	door.setup(str(col["label"]), DoorButton.PLAIN)
	UiTypography.apply(door, &"meta")
	door.clip_text = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := door.get_theme_stylebox(state)
		if box == null:
			continue
		var snug := box.duplicate() as StyleBoxFlat
		if snug == null:
			continue
		snug.content_margin_left = 4.0
		snug.content_margin_right = 4.0
		door.add_theme_stylebox_override(state, snug)
	if bool(col.get("active", false)):
		door.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		door.add_theme_font_override("font", UiTheme.bold())
	return door


static func _kit_row(holder: Control, form: Control, row: Dictionary) -> void:
	var panel := Panel.new()
	panel.name = "KitRow"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := UiTheme.box(&"Panel", &"panel")
	if base != null:
		var box := base.duplicate() as StyleBoxFlat
		box.border_color = UiTheme.color(&"border")
		panel.add_theme_stylebox_override("panel", box)
	holder.add_child(panel)
	var expanded := bool(row.get("expanded", false))
	for pair in [["ShirtSwatch", str(row.get("shirt", "#c8102e"))],
			["ShortsSwatch", str(row.get("shorts", "#ffffff"))]]:
		var chip := ColorRect.new()
		chip.name = str(pair[0])
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.color = Color.from_string(str(pair[1]), UiTheme.color(&"dim"))
		panel.add_child(chip)
	var label := CustomClubFormParts.caption(panel, "KitLabel", str(row.get("label", "")),
		&"text", &"body")
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var arrow := CustomClubFormParts.caption(panel, "Arrow", "▾" if expanded else "▸",
		&"dim", &"body")
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	form.doors["away:toggle:%d" % int(row.get("index", 0))] = panel
