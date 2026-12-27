class_name NationPicker
extends Control

const SEARCH_H := NationPickerModel.SEARCH_H
const GAP := NationPickerModel.GAP
const TEXT_SIZE := 13

var rect := Rect2()
var path := ""
var matched: Array = []
var _band: Panel = null
var _query_label: Label = null
var _caret: ColorRect = null
var _list: FloorList = null
var _path := ""
var _mark := ""
var _touch := false


func _init() -> void:
	name = "NationPicker"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	visible = false
	_build()


func _build() -> void:
	_band = Panel.new()
	_band.name = "Band"
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	_query_label = Label.new()
	_query_label.name = "Query"
	_query_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_query_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_query_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_query_label.clip_text = true
	_query_label.add_theme_font_override("font", UiTheme.medium())
	_query_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(TEXT_SIZE))
	_band.add_child(_query_label)
	_caret = ColorRect.new()
	_caret.name = "Caret"
	_caret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caret.color = UiTheme.color(&"gold")
	_band.add_child(_caret)
	_list = FloorList.new()
	_list.name = "List"
	add_child(_list)


func settle(draft: CustomClubDraft, form: CustomClubForm, vp: Vector2, touch: bool) -> void:
	_touch = touch
	if draft == null or form == null or draft.nation_open == "":
		_hide()
		return
	var anchor := form.trigger_rect(draft.nation_open)
	if anchor.size.x <= 0.0 or anchor.size.y <= 0.0:
		_hide()
		return
	path = draft.nation_open
	var found := NationPickerModel.filter(NationPickerModel.options(path), draft.nation_query)
	matched = found
	var stored := draft.text_of(path)
	var chosen := NationPickerModel.chosen_index(found, stored)
	var first := str((found[0] as Dictionary).get("id", "")) if not found.is_empty() else ""
	if path != _path:
		_path = path
		_mark = str((found[chosen] as Dictionary).get("id", "")) if chosen >= 0 else first
	elif NationPickerModel.index_of_id(found, _mark) < 0:
		_mark = first
	var placement := NationPickerModel.place(anchor, vp, NationPickerModel.fold(vp, touch),
		maxi(found.size(), 1), touch)
	rect = placement["rect"] as Rect2
	position = rect.position
	size = rect.size
	visible = true
	_band.position = Vector2.ZERO
	_band.size = Vector2(size.x, SEARCH_H)
	_band.add_theme_stylebox_override("panel",
		BoardPool.plate(Color(UiTheme.color(&"bg"), 1.0), 6, UiTheme.color(&"gold"), 1))
	_lay_band(draft.nation_query)
	var labels: Array = []
	var ids: Array = []
	var mark_idx := 0
	if found.is_empty():
		labels = [{"label": "No countries match \"%s\"." % draft.nation_query.strip_edges(),
			"id": "", "heading": true}]
		ids = [""]
		_mark = ""
		chosen = -1
	else:
		for raw in found:
			var opt: Dictionary = raw
			labels.append({"label": opt["label"], "id": opt["id"], "flag": opt["flag"]})
			ids.append(opt["id"])
		mark_idx = maxi(NationPickerModel.index_of_id(found, _mark), 0)
	_list.touch = touch
	_list.visible_cap = int(placement["rows"])
	_list.set_options(labels, chosen, ids, mark_idx)
	var list_rect := placement["list"] as Rect2
	_list.settle(Rect2(list_rect.position - rect.position, list_rect.size))


func _hide() -> void:
	visible = false
	rect = Rect2()
	path = ""
	_path = ""
	_mark = ""
	matched = []


func _lay_band(query: String) -> void:
	var empty := query == ""
	_query_label.text = NationPickerModel.PLACEHOLDER if empty else query
	_query_label.add_theme_color_override("font_color",
		UiTheme.color(&"dim") if empty else UiTheme.color(&"text"))
	_query_label.position = Vector2(10.0, 0.0)
	_query_label.size = Vector2(maxf(size.x - 20.0, 1.0), SEARCH_H)
	var text_w := 0.0
	var font := UiTheme.medium()
	if font != null:
		text_w = font.get_string_size(_query_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			ChromeDensity.read_size(TEXT_SIZE)).x
	var caret_h := 17.0
	_caret.position = Vector2(minf(10.0 + text_w + 1.0, maxf(size.x - 12.0, 10.0)),
		(SEARCH_H - caret_h) * 0.5)
	_caret.size = Vector2(1.5, caret_h)


func hit(p: Vector2) -> String:
	if not visible:
		return ""
	if _band.get_global_rect().has_point(p):
		return "nation:band"
	var idx := _list.row_at(p - global_position)
	if idx >= 0 and _list.is_selectable(idx):
		var id := _list.option_at(idx)
		if id != "":
			return "nation:pick:" + id
	return "nation:close"


func doors() -> Array:
	if not visible:
		return []
	var out: Array = [{"id": "nation:band", "node": _band}]
	var rows: Array = _list._rows
	for i in range(rows.size()):
		if _list.row_rect(i) == Rect2():
			continue
		var option_id := _list.option_at(i)
		if option_id == "" or not _list.is_selectable(i):
			continue
		out.append({"id": "nation:pick:" + option_id, "node": rows[i] as Control})
	return out


func band_rect() -> Rect2:
	return _band.get_global_rect() if visible and _band != null else Rect2()


func mark_id() -> String:
	return _mark if visible and not matched.is_empty() else ""


func move_mark(delta: int) -> void:
	if not visible or matched.is_empty() or _list.options.is_empty():
		return
	_list.move_mark(delta)
	if _list.is_selectable(_list.mark):
		_mark = _list.option_at(_list.mark)


func hover(p: Vector2) -> void:
	if not visible or matched.is_empty():
		return
	var idx := _list.row_at(p - global_position)
	if idx < 0 or not _list.is_selectable(idx):
		return
	var id := _list.option_at(idx)
	if id == "" or id == _mark:
		return
	var delta := idx - _list.mark
	var step := 1 if delta > 0 else -1
	for _i in range(absi(delta)):
		_list.move_mark(step)
	_mark = _list.option_at(_list.mark)


func scroll_by(delta: float) -> void:
	if visible and _list != null:
		_list.scroll_by(delta)


func key(flow, event: InputEventKey) -> bool:
	var draft: CustomClubDraft = flow.draft
	var code := event.keycode
	if code == KEY_ESCAPE:
		flow.press("nation:close")
		return true
	if code == KEY_UP or code == KEY_DOWN:
		move_mark(-1 if code == KEY_UP else 1)
		return true
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		var id := mark_id()
		if id != "":
			flow.press("nation:pick:" + id)
		return true
	if code == KEY_BACKSPACE:
		draft.nation_query = draft.nation_query.substr(0, maxi(draft.nation_query.length() - 1, 0))
		flow.refresh()
		return true
	if event.unicode >= 32:
		if draft.nation_query.length() < CustomClubDraft.MAX_TEXT:
			draft.nation_query += char(event.unicode)
			flow.refresh()
		return true
	return true


func handle(flow, event: InputEvent, p: Vector2) -> bool:
	if event is InputEventKey:
		if event.pressed:
			return key(flow, event as InputEventKey)
		return true
	if event is InputEventPanGesture:
		scroll_by((event as InputEventPanGesture).delta.y * SheetPointer.PAN_STEP)
		return true
	if event is InputEventMouseButton:
		return _mouse_button(flow, event as InputEventMouseButton, p)
	if event is InputEventMouseMotion:
		return _mouse_motion(flow, p)
	return true


func _mouse_button(flow, event: InputEventMouseButton, p: Vector2) -> bool:
	var button := event.button_index
	if event.pressed and button == MOUSE_BUTTON_WHEEL_DOWN:
		scroll_by(FloorList.SCROLL_STEP)
		return true
	if event.pressed and button == MOUSE_BUTTON_WHEEL_UP:
		scroll_by(-FloorList.SCROLL_STEP)
		return true
	if button == MOUSE_BUTTON_LEFT and event.pressed:
		flow.pointer.pressed = true
		flow.pointer.dragged = false
		flow.pointer.press = p
		return true
	if button == MOUSE_BUTTON_LEFT:
		var was_drag: bool = flow.pointer.dragged
		flow.pointer.pressed = false
		flow.pointer.dragged = false
		if not was_drag:
			flow.press(hit(p))
		return true
	return true


func _mouse_motion(flow, p: Vector2) -> bool:
	var pointer: CustomClubWizardPointer = flow.pointer
	if pointer.pressed and (pointer.dragged or p.distance_to(pointer.press) \
			>= CustomClubWizardPointer.DRAG_SLOP):
		pointer.dragged = true
		scroll_by(pointer.press.y - p.y)
		pointer.press = p
		return true
	hover(p)
	return true
