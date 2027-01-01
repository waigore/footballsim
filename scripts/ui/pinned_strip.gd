class_name PinnedStrip
extends Control

const BUTTON_SIZE := 15
const SWITCH_SIZE := 12
const CHIP_SIZE := 13

var _ground: ColorRect = null
var _ground_edge: ColorRect = null
var _doors: Array = []
var _band_plate: ColorRect = null
var _band_root: Control = null
var _band_doors: Array = []
var _cue_left: Label = null
var _cue_right: Label = null


func _init() -> void:
	name = "PinnedStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_ground = _rect("Ground", Color(UiTheme.color(&"bg"), 0.96))
	_ground_edge = _rect("GroundEdge", _band_edge())
	_band_plate = _rect("BandPlate", Color(UiTheme.color(&"bg"), 0.97))
	_band_root = Control.new()
	_band_root.name = "Band"
	_band_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band_root.clip_contents = true
	add_child(_band_root)
	_cue_left = _cue("‹", "StripCueLeft")
	_cue_right = _cue("›", "StripCueRight")


func settle(items: Array, vp: Vector2) -> void:
	size = vp
	var ground := Rect2()
	for item in items:
		var bar := float(item.get("bar", 0.0))
		if bar > 0.0:
			var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
			ground = Rect2(0.0, floor_y - bar, vp.x, bar)
			break
	_ground.visible = ground.size.y > 0.0
	_ground.position = ground.position
	_ground.size = ground.size
	_ground_edge.visible = ground.size.y > 0.0
	_ground_edge.position = ground.position
	_ground_edge.size = Vector2(ground.size.x, 1.0)
	var view := Rect2()
	var plate := Rect2()
	var cue_left := false
	var cue_right := false
	for item in items:
		if item.get("view") is Rect2:
			view = item["view"]
			plate = item["rect"]
			cue_left = bool(item.get("cue_left", false))
			cue_right = bool(item.get("cue_right", false))
			break
	_settle_cue(_cue_left, cue_left, view, true)
	_settle_cue(_cue_right, cue_right, view, false)
	_band_plate.visible = view.size.x > 0.0 and view.size.y > 0.0
	_band_plate.position = plate.position
	_band_plate.size = plate.size
	_band_root.position = view.position
	_band_root.size = view.size
	_band_root.visible = view.size.x > 0.0 and view.size.y > 0.0
	var used := 0
	var band_used := 0
	for item in items:
		if item.get("view") is Rect2:
			continue
		var rect: Rect2 = item["rect"]
		if bool(item.get("in_band", false)):
			_band_door_at(band_used, Rect2(rect.position - view.position, rect.size), item)
			band_used += 1
			continue
		_door_at(used, rect, item)
		used += 1
	for i in range(used, _doors.size()):
		(_doors[i] as Control).visible = false
	for i in range(band_used, _band_doors.size()):
		(_band_doors[i] as Control).visible = false


func _door_at(index: int, rect: Rect2, item: Dictionary) -> void:
	_paint(_door(index), rect, item)


func _band_door_at(index: int, rect: Rect2, item: Dictionary) -> void:
	_paint(_band_door(index), rect, item)


func _paint(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	var label := panel.get_node("Text") as Label
	var kind := str(item.get("kind", ""))
	if kind in ["head", "eu_head", "rules_head", "caption", "divider", "table_row"]:
		panel.visible = false
		label.visible = false
		return
	if kind == "band":
		panel.add_theme_stylebox_override("panel", BoardPool.plate(Color(UiTheme.color(&"bg"), 0.97), 0,
			Color(0, 0, 0, 0), 1))
		label.visible = false
		panel.visible = true
		return
	if kind == "choice":
		var on := bool(item.get("selected", false))
		var live := not bool(item.get("disabled", false))
		var fast := bool(item.get("fast", false))
		var fill: Color = UiTheme.color(&"panel_light")
		var edge: Color = UiTheme.color(&"border")
		var ink: Color = UiTheme.color(&"text")
		if on:
			fill = UiTheme.color(&"gold").darkened(0.1)
			edge = UiTheme.color(&"gold")
			ink = UiTheme.color(&"ink")
		elif fast:
			fill = UiTheme.color(&"panel")
			edge = Color(UiTheme.color(&"dim"), 0.55)
			ink = UiTheme.color(&"soft")
		if not live:
			ink = Color(UiTheme.color(&"dim"), 0.55)
		panel.add_theme_stylebox_override("panel", BoardPool.plate(fill, 6, edge, 1))
		label.add_theme_color_override("font_color", ink)
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SWITCH_SIZE))
		WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
			SWITCH_SIZE, rect), rect.size.x * 0.5,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), SWITCH_SIZE))
	elif kind == "chip":
		panel.add_theme_stylebox_override("panel", BoardPool.plate(UiTheme.color(&"panel_light"), 5,
			Color(0, 0, 0, 0), 0))
		label.add_theme_color_override("font_color", UiTheme.color(&"text"))
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHIP_SIZE))
		WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
			CHIP_SIZE, rect), rect.size.x * 0.5,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), CHIP_SIZE))
	elif kind == "inline":
		panel.add_theme_stylebox_override("panel", BoardPool.plate(Color(0, 0, 0, 0), 0,
			Color(0, 0, 0, 0), 0))
		label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHIP_SIZE - 3))
		WikiText.fill(label, str(item.get("label", "")),
			Vector2(0.0, ChromeRhythm.ascent(UiTheme.bold(), CHIP_SIZE - 3)), rect.size.x)
	else:
		_paint_button(panel, rect, item, label)
	label.visible = true
	panel.visible = true


func _paint_button(panel: Panel, rect: Rect2, item: Dictionary, label: Label) -> void:
	var primary := bool(item.get("primary", false))
	var danger := bool(item.get("danger", false))
	var enabled := not bool(item.get("disabled", false))
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(BUTTON_SIZE))
	if not enabled:
		panel.add_theme_stylebox_override("panel", BoardPool.plate(UiTheme.color(&"panel"), 7,
			UiTheme.color(&"border"), 1))
		label.add_theme_color_override("font_color",
			Color(UiTheme.color(&"dim"), 0.55))
	elif danger:
		panel.add_theme_stylebox_override("panel", BoardPool.plate(
			UiTheme.color(&"danger").darkened(0.35), 7, UiTheme.color(&"danger"), 1))
		label.add_theme_color_override("font_color", UiTheme.color(&"text"))
	else:
		panel.add_theme_stylebox_override("panel", BoardPool.plate(
			UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), 7,
			Color(UiTheme.color(&"gold"), 0.85) if primary else Color(0, 0, 0, 0),
			1 if primary else 0))
		label.add_theme_color_override("font_color",
			UiTheme.color(&"ink") if primary else UiTheme.color(&"text"))
	WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
		BUTTON_SIZE, rect), rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), BUTTON_SIZE))


func _door(index: int) -> Panel:
	return _pool(_doors, self, index)


func _band_door(index: int) -> Panel:
	return _pool(_band_doors, _band_root, index)


func _pool(pool: Array, parent: Node, index: int) -> Panel:
	return WikiNodePool.borrow(pool, parent, "Door", index, func() -> Control:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(BUTTON_SIZE),
			true, UiTheme.color(&"text"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return panel) as Panel


func _cue(glyph: String, node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = glyph
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SWITCH_SIZE))
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	label.visible = false
	add_child(label)
	return label


func _settle_cue(label: Label, shown: bool, view: Rect2, left: bool) -> void:
	label.visible = shown and view.size.x > 0.0
	if not label.visible:
		return
	label.position = Vector2(view.position.x if left else view.end.x - 9.0, view.position.y)
	label.size = Vector2(9.0, view.size.y)


func _rect(node_name: String, colour: Color) -> ColorRect:
	var out := ColorRect.new()
	out.name = node_name
	out.color = colour
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.visible = false
	add_child(out)
	return out


static func _band_edge() -> Color:
	return Color(UiTheme.color(&"text"), 0.08)
