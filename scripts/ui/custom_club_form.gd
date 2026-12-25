class_name CustomClubForm
extends Control

const ROW_H := 44.0
const GAP := 8.0
const LABEL_SHARE := 0.34
const NARROW := 440.0
const CAPTION_H := 22.0
const SEG_MIN := 116.0
const NUDGE_W := 44.0
const VALUE_W := 56.0
const END_H := 18.0
const TONES := {&"danger": &"danger", &"ok": &"live", &"dim": &"dim", &"text": &"text"}
const LABELLED := ["text", "cycle", "stepper", "slider", "toggle", "info"]

var rows: Array = []
var doors: Dictionary = {}
var sliders: Dictionary = {}
var scroll := 0.0
var _content_h := 0.0
var _hover := ""

var content_height: float:
	get:
		return ChromeRhythm.scroll_extent(_content_h, size.y)

var scroll_metrics: Dictionary:
	get:
		return {
			"name": "CustomClubForm",
			"axes": {
				"v": {"raw": _content_h, "view": size.y, "extent": content_height,
					"max": max_scroll()},
			},
		}


func _init() -> void:
	name = "Form"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func show_rows(next: Array) -> void:
	rows = next
	for child in get_children():
		remove_child(child)
		child.queue_free()
	doors.clear()
	sliders.clear()
	_hover = ""
	for i in range(rows.size()):
		var holder := Control.new()
		holder.name = "Row%d" % i
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(holder)
		_fill(holder, rows[i] as Dictionary)
	settle()


func _fill(holder: Control, row: Dictionary) -> void:
	var kind := str(row.get("kind", ""))
	var path := str(row.get("path", ""))
	if kind == "head":
		_caption(holder, "Head", str(row["label"]), &"gold", 15)
		return
	if kind == "note":
		var line := _caption(holder, "Note", str(row["label"]), TONES.get(row.get("tone"), &"dim"), 12)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return
	if LABELLED.has(kind) or kind == "segments":
		_caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
	if kind == "text":
		_field(holder, row, "edit:" + path)
	elif kind == "cycle" or kind == "stepper":
		var verbs: Array = ["prev", "next"] if kind == "cycle" else ["dec", "inc"]
		_nudge(holder, "Less", "‹" if kind == "cycle" else "−", "%s:%s" % [verbs[0], path])
		var tap: String = "edit:" + path if bool(row.get("editable", false)) else \
			("%s:%s" % [verbs[1], path] if kind == "cycle" else "")
		_field(holder, row, tap)
		_nudge(holder, "More", "›" if kind == "cycle" else "+", "%s:%s" % [verbs[1], path])
	elif kind == "slider":
		var bar := VolumeSlider.new()
		bar.name = "Bar"
		bar.set_value(float(row["unit"]))
		holder.add_child(bar)
		sliders[path] = bar
		_caption(holder, "Value", str(row["value"]), &"text", 13)
		if str(row.get("low_text", "")) != "" or str(row.get("high_text", "")) != "":
			var low := _caption(holder, "LowEnd", str(row.get("low_text", "")), &"dim", 12)
			low.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			low.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			var high := _caption(holder, "HighEnd", str(row.get("high_text", "")), &"dim", 12)
			high.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			high.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	elif kind == "toggle":
		var switch := SwitchButton.new()
		switch.name = "Switch"
		switch.set_on(bool(row["on"]))
		holder.add_child(switch)
		doors[str(row["id"])] = switch
	elif kind == "info":
		_caption(holder, "Value", str(row["value"]), &"text", 13)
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
		holder.add_child(door)
		doors[str(row["id"])] = door


func _caption(holder: Control, node_name: String, text: String, tone: StringName,
		px: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", UiTheme.color(tone))
	if tone == &"gold":
		label.add_theme_font_override("font", UiTheme.bold())
	holder.add_child(label)
	return label


func _nudge(holder: Control, node_name: String, text: String, id: String) -> void:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.set_compact(true)
	holder.add_child(door)
	doors[id] = door


func _field(holder: Control, row: Dictionary, id: String) -> void:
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
	var shown: String = str(row.get("value", "")) + ("▏" if focused else "")
	var value := _caption(panel, "Value", shown, &"text", 14)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if id != "":
		doors[id] = panel


func narrow() -> bool:
	return size.x < NARROW


func row_height(row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "head":
		return 30.0
	if kind == "note":
		var font := UiTheme.font(&"Body")
		if font == null:
			font = ThemeDB.fallback_font
		var measured := font.get_multiline_string_size(str(row["label"]),
			HORIZONTAL_ALIGNMENT_LEFT, wide, 12, -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
		var line_h := maxf(font.get_height(12), 1.0)
		var lines := maxf(1.0, roundf(measured.y / line_h))
		var spacing := 3.0
		if theme != null and theme.has_constant(&"line_spacing", &"Label"):
			spacing = float(theme.get_constant(&"line_spacing", &"Label"))
		return measured.y + (lines - 1.0) * spacing + 6.0
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(per_line_segments(wide)))
		return CAPTION_H + float(lines) * (ROW_H + GAP) - GAP
	var extra: float = END_H if kind == "slider" and (str(row.get("low_text", "")) != ""
		or str(row.get("high_text", "")) != "") else 0.0
	if LABELLED.has(kind) and narrow():
		return CAPTION_H + ROW_H + extra
	return ROW_H + extra


static func per_line_segments(wide: float) -> int:
	return maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)


func settle() -> void:
	var wide := size.x
	var y := 0.0
	var bottom := 0.0
	for i in range(rows.size()):
		var holder := get_child(i) as Control
		var tall := row_height(rows[i] as Dictionary, wide)
		holder.set_meta("rest_y", y)
		holder.position = Vector2(0.0, y)
		holder.size = Vector2(wide, tall)
		_lay_row(holder, rows[i] as Dictionary, wide, tall)
		bottom = maxf(bottom, y + tall)
		y += tall + GAP
	_content_h = bottom
	scroll = clampf(scroll, 0.0, max_scroll())
	_shift()


func _nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


func _lay_row(holder: Control, row: Dictionary, wide: float, tall: float) -> void:
	var kind := str(row.get("kind", ""))
	var x0: float = 0.0 if narrow() else wide * LABEL_SHARE
	var y0: float = CAPTION_H if narrow() and LABELLED.has(kind) else 0.0
	var cw := wide - x0
	var less_w := _nudge_width(holder, "Less")
	var more_w := _nudge_width(holder, "More")
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			node.position = Vector2.ZERO
			node.size = Vector2(x0 - GAP if x0 > 0.0 else wide, CAPTION_H if y0 > 0.0 \
				or kind == "segments" else ROW_H)
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
		elif node.name == "Less":
			_place(node, Vector2(x0, y0), Vector2(less_w, ROW_H))
		elif node.name == "More":
			_place(node, Vector2(wide - more_w, y0), Vector2(more_w, ROW_H))
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + GAP if nudged else 0.0)
			_place(node, Vector2(fx, y0), Vector2(maxf(wide - fx - (more_w + GAP if nudged
				else 0.0), 1.0), ROW_H))
			_lay_field(node)
		elif node.name == "Bar":
			_place(node, Vector2(x0, y0), Vector2(maxf(cw - VALUE_W - GAP, 1.0), ROW_H))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var vx: float = wide - VALUE_W if kind == "slider" else x0
			_place(node, Vector2(vx, y0), Vector2(VALUE_W if kind == "slider" else cw, ROW_H))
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


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent


static func _lay_field(panel: Control) -> void:
	var inset := 0.0
	if panel.has_node("Swatch"):
		var chip := panel.get_node("Swatch") as Control
		_place(chip, Vector2(8.0, 8.0), Vector2(28.0, panel.size.y - 16.0))
		inset = 40.0
	_place(panel.get_node("Value") as Control, Vector2(inset, 0.0),
		Vector2(maxf(panel.size.x - inset, 1.0), panel.size.y))


func max_scroll() -> float:
	return maxf(content_height - size.y, 0.0)


func scroll_by(dy: float) -> void:
	scroll = clampf(scroll + dy, 0.0, max_scroll())
	_shift()


func _shift() -> void:
	for child in get_children():
		var node := child as Control
		node.position.y = float(node.get_meta("rest_y", 0.0)) - scroll


func button_at(p: Vector2) -> String:
	if not get_global_rect().has_point(p):
		return ""
	for id in doors.keys():
		if (doors[id] as Control).get_global_rect().has_point(p):
			return str(id)
	return ""


func slider_at(p: Vector2) -> Array:
	if not get_global_rect().has_point(p):
		return []
	for path in sliders.keys():
		var unit := (sliders[path] as VolumeSlider).value_at(p)
		if unit >= 0.0:
			return [str(path), unit]
	return []


func visible_doors() -> Array:
	var out: Array = []
	for id in doors.keys():
		var node := doors[id] as Control
		if get_global_rect().encloses(node.get_global_rect()):
			out.append({"id": str(id), "node": node})
	return out


func set_mouse(p: Vector2) -> void:
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	for id in doors.keys():
		if doors[id].has_method("set_hover"):
			doors[id].set_hover(str(id) == next)
