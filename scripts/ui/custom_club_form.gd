class_name CustomClubForm
extends Control

const ROW_H := 44.0
const GAP := 8.0
const LABEL_SHARE := 0.34
const NARROW := 420.0
const CAPTION_H := 22.0
const SEG_MIN := 116.0
const NUDGE_W := 44.0
const VALUE_W := 56.0
const END_H := 18.0
const PIN_MIN_H := 360.0
const TONES := {&"danger": &"danger", &"ok": &"live", &"dim": &"dim", &"text": &"text"}
const LABELLED := ["text", "cycle", "stepper", "slider", "toggle", "info", "colour", "nation"]

var rows: Array = []
var doors: Dictionary = {}
var sliders: Dictionary = {}
var scroll := 0.0
var _content_h := 0.0
var _hover := ""
var _holders: Array = []
var _pin_h := 0.0
var _scroll_clip: Control = null
var _thumb: ColorRect = null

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
	_scroll_clip = Control.new()
	_scroll_clip.name = "ScrollArea"
	_scroll_clip.clip_contents = true
	_scroll_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scroll_clip)
	_thumb = ColorRect.new()
	_thumb.name = "ScrollThumb"
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tint := UiTheme.color(&"soft")
	tint.a = 0.65
	_thumb.color = tint
	_thumb.z_index = 30
	_thumb.visible = false
	add_child(_thumb)


func show_rows(next: Array) -> void:
	rows = next
	for holder in _holders:
		if is_instance_valid(holder):
			var node := holder as Node
			node.get_parent().remove_child(node)
			node.queue_free()
	_holders.clear()
	doors.clear()
	sliders.clear()
	_hover = ""
	for i in range(rows.size()):
		var holder := Control.new()
		holder.name = "Row%d" % i
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scroll_clip.add_child(holder)
		_holders.append(holder)
		_fill(holder, rows[i] as Dictionary)
	settle()


func _fill(holder: Control, row: Dictionary) -> void:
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
	if CustomClubFormParts.fill_special(holder, self, row):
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


func narrow() -> bool:
	return size.x < NARROW


func row_height(row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "head":
		return 30.0
	if kind == "note":
		return CustomClubFormParts.note_height(str(row["label"]), wide, theme)
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(per_line_segments(wide)))
		return CAPTION_H + float(lines) * (ROW_H + GAP) - GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row", "inspector_bar"]:
		return ROW_H
	if kind == "info":
		return CustomClubFormParts.info_height(str(row["value"]), wide, narrow(), LABEL_SHARE, ROW_H, CAPTION_H)
	if kind == "colour": return (CAPTION_H if narrow() else 0.0) + ColourPickerPanel.row_height(row, narrow())
	if kind == "date": return CustomClubDatePicker.row_height(row, wide, narrow())
	var extra: float = END_H if kind == "slider" and (str(row.get("low_text", "")) != "" or str(row.get("high_text", "")) != "") else 0.0
	if LABELLED.has(kind) and narrow(): return CAPTION_H + ROW_H + extra
	return ROW_H + extra


static func per_line_segments(wide: float) -> int:
	return maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)


func settle() -> void:
	var wide := size.x
	var pin_mode := size.y >= PIN_MIN_H and rows.any(func(row): return bool((row as Dictionary).get("pin", false)))
	var pin_y := 0.0
	var scroll_y := 0.0
	var scroll_bottom := 0.0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var holder := _holders[i] as Control
		var tall := row_height(row, wide)
		var pin := pin_mode and bool(row.get("pin", false))
		var target: Node = self if pin else _scroll_clip
		if holder.get_parent() != target:
			holder.get_parent().remove_child(holder)
			target.add_child(holder)
		holder.z_index = 10 if pin else 0
		var rest := pin_y if pin else scroll_y
		if pin:
			pin_y += tall + GAP
		else:
			scroll_y += tall + GAP
			scroll_bottom = maxf(scroll_bottom, rest + tall)
		holder.set_meta("rest_y", rest)
		holder.set_meta("pinned", pin)
		holder.position = Vector2(0.0, rest)
		holder.size = Vector2(wide, tall)
		_lay_row(holder, row, wide, tall)
	_pin_h = pin_y if pin_mode else 0.0
	_scroll_clip.position = Vector2(0.0, _pin_h)
	_scroll_clip.size = Vector2(wide, maxf(size.y - _pin_h, 1.0))
	_content_h = _pin_h + scroll_bottom
	scroll = clampf(scroll, 0.0, max_scroll())
	_shift()


func _nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


func _lay_row(holder: Control, row: Dictionary, wide: float, tall: float) -> void:
	var kind := str(row.get("kind", ""))
	if kind == "summary":
		var value := holder.get_node("Value") as Label
		value.text = str(row.get("compact", row.get("value", ""))) if narrow() else str(row.get("value", ""))
	if kind == "date":
		var picker := holder.get_node("DatePicker") as CustomClubDatePicker
		if picker != null:
			picker.settle(holder, wide, tall, narrow())
		return
	if CustomClubFormParts.lay_special(holder, kind, wide, 0.0):
		return
	var x0: float = 0.0 if narrow() or not (LABELLED.has(kind) or kind == "segments") else wide * LABEL_SHARE
	var y0: float = CAPTION_H if narrow() and LABELLED.has(kind) else 0.0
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
			node.size = Vector2(x0 - GAP if x0 > 0.0 else wide, CAPTION_H if y0 > 0.0 or kind == "segments" or kind == "info" else ROW_H)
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
			_place(node, Vector2(fx, y0), Vector2(maxf(wide - fx - (more_w + GAP if nudged else 0.0), 1.0), ROW_H))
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
			_place(node, Vector2(x0, y0 + ROW_H), Vector2(bar.size.x if bar != null else maxf(cw - VALUE_W - GAP, 1.0), END_H))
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


func max_scroll() -> float:
	return maxf(content_height - size.y, 0.0)


func trigger_rect(path: String) -> Rect2:
	var node := doors.get("nation:" + path, null) as Control
	if node == null or not node.is_visible_in_tree():
		return Rect2()
	return node.get_global_rect()


func scroll_by(dy: float) -> void:
	scroll = clampf(scroll + dy, 0.0, max_scroll())
	_shift()


func _shift() -> void:
	for i in range(_holders.size()):
		var node := _holders[i] as Control
		var pinned := bool(node.get_meta("pinned", false))
		node.position.y = float(node.get_meta("rest_y", 0.0)) - (0.0 if pinned else scroll)
	_update_thumb()


func _update_thumb() -> void:
	CustomClubFormParts.update_thumb(_thumb, size, _pin_h, _content_h, scroll, max_scroll())


func reveal_door(id: String) -> void:
	var node := doors.get(id, null) as Control
	if node == null:
		return
	var holder: Node = node
	while holder != null and holder.get_parent() != _scroll_clip:
		holder = holder.get_parent()
	if holder == null:
		return
	var row_holder := holder as Control
	var top := float(row_holder.get_meta("rest_y", 0.0))
	var bottom := top + row_holder.size.y
	var view_h := maxf(size.y - _pin_h, 1.0)
	var want := scroll
	if bottom > scroll + view_h:
		want = bottom - view_h + 8.0
	elif top < scroll:
		want = top
	scroll = clampf(want, 0.0, max_scroll())
	_shift()


func button_at(p: Vector2) -> String:
	if not get_global_rect().has_point(p):
		return ""
	for id in doors.keys():
		var node := doors[id] as Control
		if not node.visible or node is BaseButton and (node as BaseButton).disabled:
			continue
		if not node.get_global_rect().has_point(p):
			continue
		if _scroll_clip.is_ancestor_of(node) \
				and not _scroll_clip.get_global_rect().has_point(p):
			continue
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
		if node is BaseButton and (node as BaseButton).disabled:
			continue
		var visible := node.visible and get_global_rect().encloses(node.get_global_rect())
		if _scroll_clip.is_ancestor_of(node):
			visible = _scroll_clip.get_global_rect().encloses(node.get_global_rect())
		if visible:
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
