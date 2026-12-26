class_name CustomClubFormRows
extends RefCounted

const ROW_H := 44.0
const GAP := 8.0
const LABEL_SHARE := 0.34
const NARROW := 420.0
const CAPTION_H := 22.0
const SEG_MIN := 116.0
const NUDGE_W := 44.0
const VALUE_W := 56.0
const END_H := 18.0
const TONES := {&"danger": &"danger", &"ok": &"live", &"dim": &"dim", &"text": &"text"}
const LABELLED := ["text", "cycle", "stepper", "slider", "toggle", "info", "colour"]


static func fill(form: Control, holder: Control, row: Dictionary) -> void:
	var kind := str(row.get("kind", ""))
	var path := str(row.get("path", ""))
	var doors: Dictionary = form.doors
	var sliders: Dictionary = form.sliders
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
		CustomClubFormParts.caption(holder, "Value", str(row["value"]), &"text", 13)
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


static func row_height(row: Dictionary, wide: float, is_narrow: bool, loaded: Theme) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "head":
		return 30.0
	if kind == "note":
		return CustomClubFormParts.note_height(str(row["label"]), wide, loaded)
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(per_line_segments(wide)))
		return CAPTION_H + float(lines) * (ROW_H + GAP) - GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row", "inspector_bar"]:
		return ROW_H
	if kind == "info":
		return CustomClubFormParts.info_height(str(row["value"]), wide, is_narrow, LABEL_SHARE, ROW_H, CAPTION_H)
	if kind == "colour": return (CAPTION_H if is_narrow else 0.0) + ColourPickerPanel.row_height(row, is_narrow)
	if kind == "date": return CustomClubDatePicker.row_height(row, wide, is_narrow)
	var extra: float = END_H if kind == "slider" and (str(row.get("low_text", "")) != ""
		or str(row.get("high_text", "")) != "") else 0.0
	if LABELLED.has(kind) and is_narrow:
		return CAPTION_H + ROW_H + extra
	return ROW_H + extra


static func per_line_segments(wide: float) -> int:
	return maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)


static func lay_row(holder: Control, row: Dictionary, wide: float, tall: float) -> void:
	var kind := str(row.get("kind", ""))
	if kind == "summary":
		var value := holder.get_node("Value") as Label
		value.text = str(row.get("compact", row.get("value", ""))) if wide < NARROW \
			else str(row.get("value", ""))
	if kind == "date":
		var picker := holder.get_node("DatePicker") as CustomClubDatePicker
		if picker != null:
			picker.settle(holder, wide, tall, wide < NARROW)
		return
	if CustomClubFormParts.lay_special(holder, kind, wide, 0.0):
		return
	var x0: float = 0.0 if wide < NARROW or not (LABELLED.has(kind) or kind == "segments") \
		else wide * LABEL_SHARE
	var y0: float = CAPTION_H if wide < NARROW and LABELLED.has(kind) else 0.0
	if kind == "colour":
		var picker := holder.get_node("ColourPicker") as ColourPickerPanel
		_place(picker, Vector2(x0, y0), Vector2(maxf(wide - x0, 1.0), tall - y0))
		picker.settle(maxf(wide - x0, 1.0))
	var cw := wide - x0
	var less_w := _nudge_width(holder, "Less")
	var more_w := _nudge_width(holder, "More")
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			node.position = Vector2.ZERO
			node.size = Vector2(x0 - GAP if x0 > 0.0 else wide,
				CAPTION_H if y0 > 0.0 or kind == "segments" or kind == "info" else ROW_H)
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
			if node.name == "Note":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "Less":
			_place(node, Vector2(x0, y0), Vector2(less_w, ROW_H))
		elif node.name == "More":
			_place(node, Vector2(wide - more_w, y0), Vector2(more_w, ROW_H))
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + GAP if nudged else 0.0)
			_place(node, Vector2(fx, y0), Vector2(maxf(wide - fx - (more_w + GAP if nudged
				else 0.0), 1.0), ROW_H))
			CustomClubFormParts.lay_field(node)
		elif node.name == "Bar":
			_place(node, Vector2(x0, y0), Vector2(maxf(cw - VALUE_W - GAP, 1.0), ROW_H))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var vx: float = wide - VALUE_W if kind == "slider" else x0
			var vh: float = maxf(tall - y0, ROW_H) if kind == "info" else ROW_H
			_place(node, Vector2(vx, y0), Vector2(VALUE_W if kind == "slider" else cw, vh))
			if kind == "info":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "LowEnd" or node.name == "HighEnd":
			var bar := holder.get_node_or_null("Bar") as Control
			_place(node, Vector2(x0, y0 + ROW_H),
				Vector2(bar.size.x if bar != null else maxf(cw - VALUE_W - GAP, 1.0), END_H))
		elif node.name == "Switch":
			_place(node, Vector2(x0, y0), Vector2(SwitchButton.WIDTH, ROW_H))
		elif node.name.begins_with("Seg"):
			var per := per_line_segments(wide)
			var at := int(node.name.trim_prefix("Seg"))
			var each := (wide - GAP * float(per - 1)) / float(per)
			var line := floorf(float(at) / float(per))
			_place(node, Vector2(float(at % per) * (each + GAP), CAPTION_H + line
				* (ROW_H + GAP)), Vector2(each, ROW_H))


static func _nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent
