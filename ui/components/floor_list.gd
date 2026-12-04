class_name FloorList
extends Panel

signal picked(index: int)
signal closed

const ROW_H := 30.0
const RADIUS := 7
const PAD := 5.0
const GAP := 2.0
const EDGE_INSET := 8.0
const TOP_FLOOR := LeagueChrome.HEADER
const VISIBLE_CAP := 5
const MARK_W := 3.0
const LABEL_SIZE := 11
const SCROLL_STEP := 24.0

var options: Array = []
var ids: Array = []
var mark := 0
var selected := 0
var touch := false
var scroll := 0.0

var _rows: Array = []


func _init() -> void:
	name = "FloorList"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	add_theme_stylebox_override("panel", BoardPool.plate(
		Color(UiTheme.color(&"bg"), 0.985), RADIUS, UiTheme.color(&"gold"), 1))


func set_options(labels: Array, chosen: int, option_ids: Array = []) -> void:
	options = labels.duplicate()
	ids = option_ids.duplicate() if not option_ids.is_empty() else labels.duplicate()
	selected = clampi(chosen, 0, maxi(options.size() - 1, 0))
	mark = selected
	scroll = 0.0
	_settle_rows()


func items() -> Array:
	var out: Array = []
	for i in range(_rows.size()):
		var seat := _rows[i] as Panel
		if not seat.visible:
			continue
		out.append({"index": i, "label": str(options[i]) if i < options.size() else "",
			"rect": Rect2(seat.position + position, seat.size), "selected": i == selected,
			"marked": i == mark})
	return out


func row_h(touch_rows: bool) -> float:
	return UiChrome.tap_h(ROW_H, touch_rows)


func visible_rows() -> int:
	return mini(VISIBLE_CAP, options.size())


func height_for(rows: int, touch_rows: bool = false) -> float:
	return PAD * 2.0 + float(rows) * row_h(touch_rows) + float(maxi(rows - 1, 0)) * GAP


func list_height() -> float:
	return height_for(visible_rows(), touch)


func fits_below(anchor: Rect2, fold: float) -> bool:
	return anchor.end.y + GAP + list_height() <= fold - EDGE_INSET


func place(anchor: Rect2, vp: Vector2, fold: float) -> Rect2:
	var height := list_height()
	var left := clampf(anchor.position.x, EDGE_INSET,
		maxf(EDGE_INSET, vp.x - anchor.size.x - EDGE_INSET))
	var below: float = anchor.end.y + GAP
	var above: float = anchor.position.y - GAP - height
	var top := below if fits_below(anchor, fold) else above
	var lowest: float = maxf(minf(fold, vp.y) - EDGE_INSET - height, TOP_FLOOR)
	return Rect2(Vector2(left, clampf(top, TOP_FLOOR, lowest)), Vector2(anchor.size.x, height))


func settle(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	visible = true
	scroll = _scroll_for(mark)
	_layout_rows()


func window(anchor: Rect2, vp: Vector2, fold: float) -> Dictionary:
	var panel := place(anchor, vp, fold)
	var step := row_h(touch)
	var room := height_for(visible_rows(), touch) - PAD * 2.0
	var offset := _scroll_for(mark)
	var rows: Array = []
	for i in range(options.size()):
		var line := float(i) * (step + GAP) - offset
		if line < -0.5 or line + step > room + 0.5:
			continue
		rows.append({"index": i, "label": str(options[i]),
			"rect": Rect2(panel.position.x + PAD, panel.position.y + PAD + line,
				maxf(panel.size.x - PAD * 2.0, 0.0), step)})
	return {"rect": panel, "rows": rows}


func _scroll_for(at: int) -> float:
	var step := row_h(touch) + GAP
	var room := height_for(visible_rows(), touch) - PAD * 2.0
	var top := float(at) * step
	if top < 0.0:
		return 0.0
	if top + row_h(touch) > room:
		return clampf(top + row_h(touch) - room, 0.0, max_scroll())
	return clampf(top, 0.0, max_scroll())


func scroll_index() -> int:
	if options.is_empty():
		return 0
	return mark


func row_rect(index: int) -> Rect2:
	if index < 0 or index >= _rows.size():
		return Rect2()
	var seat := _rows[index] as Panel
	if not seat.visible:
		return Rect2()
	return Rect2(seat.position + position, seat.size)


func option_at(index: int) -> String:
	if index < 0 or index >= ids.size():
		return ""
	return str(ids[index])


func hit_id(p: Vector2, nation: String) -> String:
	var index := row_at(p)
	if index < 0:
		return ""
	return "wpick:%s:%s" % [nation, option_at(index)]


func owns(p: Vector2) -> bool:
	return size.y > 0.0 and Rect2(position, size).has_point(p)


func row_at(p: Vector2) -> int:
	if not Rect2(position, size).has_point(p):
		return -1
	for i in range(_rows.size()):
		var seat := _rows[i] as Panel
		if not seat.visible:
			continue
		if Rect2(seat.position + position, seat.size).has_point(p):
			return i
	return -1


func move_mark(delta: int) -> void:
	if options.is_empty():
		return
	mark = clampi(mark + delta, 0, options.size() - 1)
	_keep_mark_in_view()


func mark_first() -> void:
	mark = 0
	_keep_mark_in_view()


func mark_last() -> void:
	mark = maxi(options.size() - 1, 0)
	_keep_mark_in_view()


func scroll_by(delta: float) -> void:
	var before := scroll
	scroll = clampf(scroll + delta, 0.0, max_scroll())
	if not is_equal_approx(before, scroll):
		_layout_rows()


func max_scroll() -> float:
	var over := options.size() - visible_rows()
	if over <= 0:
		return 0.0
	return float(over) * (row_h(touch) + GAP)


func pick(index: int) -> bool:
	if index < 0 or index >= options.size():
		return false
	selected = index
	mark = index
	_settle_rows()
	picked.emit(index)
	return true


func _settle_rows() -> void:
	while _rows.size() < options.size():
		_rows.append(_build_row(_rows.size()))
	_layout_rows()


func _layout_rows() -> void:
	var step := row_h(touch)
	var room := list_height() - PAD * 2.0
	scroll = clampf(scroll, 0.0, max_scroll())
	for i in range(_rows.size()):
		var seat := _rows[i] as Panel
		if i >= options.size():
			seat.visible = false
			continue
		var line := float(i) * (step + GAP) - scroll
		seat.visible = line >= -0.5 and line + step <= room + 0.5
		seat.position = Vector2(PAD, PAD + line)
		seat.size = Vector2(maxf(size.x - PAD * 2.0, 0.0), step)
		_paint_row(i, seat)


func _keep_mark_in_view() -> void:
	var step := row_h(touch) + GAP
	var room := list_height() - PAD * 2.0
	var top := float(mark) * step
	if top < scroll:
		scroll = top
	elif top + row_h(touch) > scroll + room:
		scroll = top + row_h(touch) - room
	scroll = clampf(scroll, 0.0, max_scroll())
	_layout_rows()


func _paint_row(index: int, seat: Panel) -> void:
	var on := index == selected
	var lit := index == mark
	var fill := Color(0, 0, 0, 0)
	var edge := Color(0, 0, 0, 0)
	var ink := UiTheme.color(&"text")
	if on:
		fill = Color(UiTheme.color(&"gold"), 0.16)
		edge = Color(UiTheme.color(&"gold"), 0.55)
		ink = UiTheme.color(&"gold")
	elif lit:
		fill = UiTheme.color(&"panel_light")
		edge = UiTheme.color(&"border")
	seat.add_theme_stylebox_override("panel",
		BoardPool.plate(fill, 5, edge, 1 if edge.a > 0.0 else 0))
	var mark_bar := seat.get_node("Mark") as ColorRect
	mark_bar.visible = lit
	mark_bar.color = UiTheme.color(&"gold")
	mark_bar.position = Vector2(2.0, 5.0)
	mark_bar.size = Vector2(MARK_W, maxf(seat.size.y - 10.0, 0.0))
	var label := seat.get_node("Text") as Label
	label.text = str(options[index])
	label.add_theme_color_override("font_color", ink)
	label.position = Vector2(MARK_W + 8.0, 0.0)
	label.size = Vector2(maxf(seat.size.x - MARK_W - 12.0, 0.0), seat.size.y)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _build_row(index: int) -> Panel:
	var seat := Panel.new()
	seat.name = "Option%d" % index
	seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seat.add_theme_stylebox_override("panel",
		BoardPool.plate(Color(0, 0, 0, 0), 5, Color(0, 0, 0, 0), 0))
	var mark_bar := ColorRect.new()
	mark_bar.name = "Mark"
	mark_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark_bar.visible = false
	seat.add_child(mark_bar)
	var label := Label.new()
	label.name = "Text"
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	seat.add_child(label)
	add_child(seat)
	return seat
