class_name CustomClubFormRows
extends RefCounted

const ROW_H := 44.0
const GAP := 8.0
const LABEL_SHARE := 0.34
const CAPTION_H := 22.0
const SEG_MIN := 116.0
const END_H := 18.0
const TAG_W := 108.0
const TONES := {&"danger": &"danger", &"ok": &"live", &"dim": &"dim", &"text": &"text"}
const LABELLED := ["text", "cycle", "stepper", "slider", "toggle", "info", "colour", "nation"]


static func fill(holder: Control, form: Control, doors: Dictionary, sliders: Dictionary,
		row: Dictionary) -> void:
	if row.has("lock"):
		CustomClubLockParts.attach(holder, form, row)
	var kind := str(row.get("kind", ""))
	var path := str(row.get("path", ""))
	if kind == "head":
		CustomClubFormParts.caption(holder, "Head", str(row["label"]), &"gold", 15)
		return
	if kind == "note":
		var line := CustomClubFormParts.caption(holder, "Note", "",
			TONES.get(row.get("tone"), &"dim"), 12)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		line.clip_text = false
		line.set_meta("wrap_text", str(row["label"]))
		line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return
	if CustomClubFormParts.fill_special(holder, form, row):
		return
	if LABELLED.has(kind) or kind == "segments":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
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
		var tag := CustomClubFormParts.caption(holder, "Value", str(row["value"]), &"text", 13)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		tag.clip_text = false
		CustomClubFormParts.slider_ends(holder, row)
	elif kind == "toggle":
		var switch := SwitchButton.new()
		switch.name = "Switch"
		switch.set_on(bool(row["on"]))
		holder.add_child(switch)
		doors[str(row["id"])] = switch
	elif kind == "info":
		var info_line := CustomClubFormParts.caption(holder, "Value", "", &"text", 13)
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
		door.add_theme_font_size_override("font_size", 13)
		if bool(row.get("disabled", false)):
			door.disabled = true
			door.modulate.a = 0.45
		holder.add_child(door)
		doors[str(row["id"])] = door


static func per_line_segments(wide: float) -> int:
	return maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)


static func lay_row(holder: Control, row: Dictionary, wide: float, tall: float,
		narrow: bool) -> void:
	var kind := str(row.get("kind", ""))
	if kind == "summary":
		var value := holder.get_node("Value") as Label
		value.text = str(row.get("compact", row.get("value", ""))) if narrow \
			else str(row.get("value", ""))
	if kind == "date":
		var picker := holder.get_node("DatePicker") as CustomClubDatePicker
		if picker != null:
			picker.settle(holder, wide, tall, narrow)
		return
	if CustomClubFormParts.lay_special(holder, kind, wide, 0.0):
		return
	if kind == "slider":
		_lay_slider(holder, wide, narrow)
		return
	var x0: float = 0.0 if narrow or not (LABELLED.has(kind) or kind == "segments") \
		else wide * LABEL_SHARE
	var locked := holder.has_node("Lock")
	x0 = CustomClubLockParts.label_x(wide, x0, locked)
	var y0: float = CAPTION_H if narrow and LABELLED.has(kind) else 0.0
	if kind == "colour":
		var picker := holder.get_node("ColourPicker") as ColourPickerPanel
		CustomClubFormParts.place(picker, Vector2(x0, y0),
			Vector2(maxf(wide - x0, 1.0), tall - y0))
		picker.settle(maxf(wide - x0, 1.0))
	CustomClubLockParts.lay_controls(holder, kind, wide, tall, x0, y0, locked)


static func _lay_slider(holder: Control, wide: float, narrow: bool) -> void:
	var bar := holder.get_node("Bar") as Control
	var label := holder.get_node("Label") as Control
	var tag := holder.get_node("Value") as Control
	if narrow:
		CustomClubFormParts.place(label, Vector2.ZERO,
			Vector2(maxf(wide - TAG_W - GAP, 1.0), CAPTION_H))
		CustomClubFormParts.place(tag, Vector2(maxf(wide - TAG_W, 0.0), 0.0),
			Vector2(TAG_W, CAPTION_H))
		CustomClubFormParts.place(bar, Vector2(0.0, CAPTION_H), Vector2(wide, ROW_H))
	else:
		var x0 := wide * LABEL_SHARE
		CustomClubFormParts.place(label, Vector2.ZERO, Vector2(maxf(x0 - GAP, 1.0), ROW_H))
		CustomClubFormParts.place(bar, Vector2(x0, 0.0),
			Vector2(maxf(wide - TAG_W - GAP - x0, 1.0), ROW_H))
		CustomClubFormParts.place(tag, Vector2(maxf(wide - TAG_W, 0.0), 0.0),
			Vector2(TAG_W, ROW_H))
	(bar as VolumeSlider).settle()
	var ends_y := bar.position.y + ROW_H
	for end_name in ["LowEnd", "HighEnd"]:
		var end := holder.get_node_or_null(end_name) as Control
		if end != null:
			CustomClubFormParts.place(end, Vector2(bar.position.x, ends_y),
				Vector2(bar.size.x, END_H))
