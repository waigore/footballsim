class_name FloorList
extends Control

signal picked(index: int)
signal closed

const ROW_H := FloorListMetrics.ROW_H
const RADIUS := 7
const PAD := FloorListMetrics.PAD
const GAP := FloorListMetrics.GAP
const EDGE_INSET := FloorListMetrics.EDGE_INSET
const TOP_FLOOR := FloorListMetrics.TOP_FLOOR
const VISIBLE_CAP := FloorListMetrics.VISIBLE_CAP
const SCROLL_STEP := 24.0
const SCROLL_BAR_W := 3.0

var options: Array = []
var ids: Array = []
var headings: Array = []
var flags: Array = []
var indents: Array = []
var visible_cap := VISIBLE_CAP
var mark := 0
var selected := 0
var touch := false
var scroll := 0.0

var _rows: Array = []
var _skin: Panel = null
var _bar: ColorRect = null


func _init() -> void:
	name = "FloorList"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_ensure_skin()


func _ensure_skin() -> void:
	if _skin != null:
		return
	_skin = Panel.new()
	_skin.name = "Skin"
	_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin.add_theme_stylebox_override("panel", BoardPool.plate(
		Color(UiTheme.color(&"bg"), 0.985), RADIUS, UiTheme.color(&"gold"), 1))
	add_child(_skin)
	_bar = ColorRect.new()
	_bar.name = "ScrollBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.color = Color(UiTheme.color(&"gold"), 0.65)
	_bar.visible = false
	add_child(_bar)
	_paint_skin()


func set_options(labels: Array, chosen: int, option_ids: Array = [], marked: int = -1) -> void:
	options = []
	ids = []
	headings = []
	flags = []
	indents = []
	for i in range(labels.size()):
		var entry: Variant = labels[i]
		if entry is Dictionary:
			var cell: Dictionary = entry
			options.append(str(cell.get("label", "")))
			ids.append(str(cell.get("id", cell.get("label", ""))))
			headings.append(bool(cell.get("heading", false)))
			flags.append(cell.get("flag", null))
			indents.append(float(cell.get("indent", 0.0)))
		else:
			options.append(str(entry))
			ids.append(str(option_ids[i]) if i < option_ids.size() else str(entry))
			headings.append(false)
			flags.append(null)
			indents.append(0.0)
	selected = -1 if chosen < 0 else clampi(chosen, 0, maxi(options.size() - 1, 0))
	if selected >= 0 and not is_selectable(selected):
		selected = FloorListMetrics.first_selectable(headings, options.size())
	mark = clampi(marked, 0, maxi(options.size() - 1, 0))
	if marked < 0 or not is_selectable(mark):
		mark = selected if is_selectable(selected) else 0
	scroll = 0.0
	_settle_rows()


func items() -> Array:
	var out: Array = []
	for i in range(_rows.size()):
		var seat := _rows[i] as Panel
		if not seat.visible:
			continue
		out.append({"index": i, "label": str(options[i]) if i < options.size() else "",
			"rect": _rect_of(seat), "selected": i == selected, "marked": i == mark,
			"heading": headings[i] if i < headings.size() else false,
			"selectable": is_selectable(i)})
	return out


func visible_rows() -> int:
	return mini(maxi(visible_cap, 1), options.size())


func is_selectable(index: int) -> bool:
	if index < 0 or index >= options.size():
		return false
	return not (headings[index] if index < headings.size() else false)


func list_height() -> float:
	return FloorListMetrics.height_for(visible_rows(), touch)


func settle(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	visible = true
	var limit := max_scroll()
	if mark == selected and mark > 0 and not is_selectable(mark - 1):
		var step := FloorListMetrics.row_h(touch) + GAP
		scroll = clampf(float(mark - 1) * step, 0.0, limit)
		if FloorListMetrics.keep_in_view(mark, scroll, options.size(),
				visible_rows(), touch) > scroll:
			scroll = FloorListMetrics.scroll_for(mark, options.size(), visible_rows(), touch)
	else:
		scroll = FloorListMetrics.scroll_for(mark, options.size(), visible_rows(), touch)
	_layout_rows()


func _paint_skin() -> void:
	if _skin == null:
		return
	_skin.position = Vector2.ZERO
	_skin.size = size
	_skin.visible = size.y > 0.0


func row_rect(index: int) -> Rect2:
	if index < 0 or index >= _rows.size():
		return Rect2()
	var seat := _rows[index] as Panel
	if not seat.visible:
		return Rect2()
	return _rect_of(seat)


func option_at(index: int) -> String:
	if index < 0 or index >= ids.size():
		return ""
	return str(ids[index])


func hit_id(p: Vector2, nation: String) -> String:
	var index := row_at(p)
	if index < 0 or not is_selectable(index):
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
		if _rect_of(seat).has_point(p):
			return i
	return -1


func move_mark(delta: int) -> void:
	if options.is_empty():
		return
	mark = FloorListMetrics.step_selectable(headings, options.size(), mark, signi(delta))
	scroll = FloorListMetrics.keep_in_view(mark, scroll, options.size(), visible_rows(), touch)
	_layout_rows()


func mark_first() -> void:
	mark = FloorListMetrics.first_selectable(headings, options.size())
	scroll = FloorListMetrics.keep_in_view(mark, scroll, options.size(), visible_rows(), touch)
	_layout_rows()


func mark_last() -> void:
	mark = options.size() - 1
	while mark > 0 and not is_selectable(mark):
		mark -= 1
	if not is_selectable(mark):
		mark = FloorListMetrics.first_selectable(headings, options.size())
	scroll = FloorListMetrics.keep_in_view(mark, scroll, options.size(), visible_rows(), touch)
	_layout_rows()


func scroll_by(delta: float) -> void:
	var before := scroll
	scroll = clampf(scroll + delta, 0.0, max_scroll())
	if not is_equal_approx(before, scroll):
		_layout_rows()


func max_scroll() -> float:
	return FloorListMetrics.max_scroll(options.size(), visible_rows(), touch)


func pick(index: int) -> bool:
	if index < 0 or index >= options.size():
		return false
	if not is_selectable(index):
		return false
	selected = index
	mark = index
	_settle_rows()
	picked.emit(index)
	return true


func _rect_of(seat: Control) -> Rect2:
	return Rect2(seat.position + position, seat.size)


func _settle_rows() -> void:
	while _rows.size() < options.size():
		_rows.append(_build_row(_rows.size()))
	_layout_rows()


func _layout_rows() -> void:
	var step := FloorListMetrics.row_h(touch)
	var room := list_height() - PAD * 2.0
	scroll = clampf(scroll, 0.0, max_scroll())
	_paint_skin()
	for i in range(_rows.size()):
		var seat := _rows[i] as Panel
		if i >= options.size():
			seat.visible = false
			continue
		var line := float(i) * (step + GAP) - scroll
		seat.visible = line >= -0.5 and line + step <= room + 0.5
		seat.position = Vector2(PAD, PAD + line)
		seat.size = Vector2(maxf(size.x - PAD * 2.0, 0.0), step)
		var heading := not is_selectable(i)
		var flag: Texture2D = flags[i] as Texture2D if i < flags.size() else null
		var indent := float(indents[i]) if i < indents.size() else 0.0
		(seat as FloorOptionRow).paint(str(options[i]), i == selected and not heading,
			i == mark and not heading, flag, heading, indent)
	_paint_bar(room)


func _paint_bar(room: float) -> void:
	if _bar == null:
		return
	var limit := max_scroll()
	_bar.visible = limit > 0.0 and size.x > 0.0
	if not _bar.visible:
		return
	var fraction := float(visible_rows()) / float(maxi(options.size(), 1))
	var thumb := clampf(room * fraction, 16.0, room)
	var travel := maxf(room - thumb, 0.0)
	var offset := clampf(scroll / limit, 0.0, 1.0) * travel
	_bar.position = Vector2(size.x - PAD - SCROLL_BAR_W, PAD + offset)
	_bar.size = Vector2(SCROLL_BAR_W, thumb)
	_bar.move_to_front()


func _build_row(index: int) -> FloorOptionRow:
	var seat := FloorOptionRow.new()
	seat.name = "Option%d" % index
	add_child(seat)
	return seat

