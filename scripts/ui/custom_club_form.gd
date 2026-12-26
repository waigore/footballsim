class_name CustomClubForm
extends Control

const ROW_H := CustomClubFormLayout.ROW_H
const LABEL_SHARE := CustomClubFormLayout.LABEL_SHARE
const CAPTION_H := CustomClubFormLayout.CAPTION_H
const NARROW := CustomClubFormLayout.NARROW
const LABELLED := CustomClubFormLayout.LABELLED
const TONES := {&"danger": &"danger", &"ok": &"live", &"dim": &"dim", &"text": &"text"}

var rows: Array = []
var doors: Dictionary = {}
var sliders: Dictionary = {}
var scroll := 0.0
var layout: CustomClubFormLayout = null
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
	layout = CustomClubFormLayout.new(self)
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
	return layout.row_height(row, wide)


func settle() -> void:
	layout.settle()


func max_scroll() -> float:
	return maxf(content_height - size.y, 0.0)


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
