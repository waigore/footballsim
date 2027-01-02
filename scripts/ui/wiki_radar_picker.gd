class_name WikiRadarPicker
extends RefCounted

const ACTION_AUTHORITY := {
	"close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"field": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"outside": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"pick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



const PAD := WikiPickerChrome.PAD
const GAP := WikiPickerChrome.GAP
const HDR_DESK := WikiPickerChrome.HDR_DESK
const HDR_TOUCH := WikiPickerChrome.HDR_TOUCH
const ROW_DESK := WikiPickerChrome.ROW_DESK
const ROW_TOUCH := WikiPickerChrome.ROW_TOUCH
const FIELD_DESK := 34.0
const FIELD_TOUCH := 44.0
const FOOTER_H := WikiPickerChrome.FOOTER_H
const NOTE_H := 44.0
const MAX_PANEL_W := 560.0
const MAX_ROWS := 12

var query := ""
var scroll := 0.0
var highlight := -1
var items: Array = []

var _open := false
var _screen = null
var _viewed_id := ""
var _field: LineEdit = null


func is_open() -> bool:
	return _open


func open(screen: Object, viewed_id: String) -> void:
	_screen = screen
	_viewed_id = viewed_id
	_open = true
	query = ""
	scroll = 0.0
	highlight = -1
	items = []
	if screen != null:
		WikiPickerChrome.dismiss_overlays(screen, true, true)
		_ensure_field()
		_field.text = ""
		_field.grab_focus()
		layout(screen.design_vp())
		screen.queue_redraw()


func close() -> void:
	_open = false
	if _field != null:
		_field.release_focus()
		_field.visible = false


func field_control() -> LineEdit:
	return _field


func set_query(text: String) -> void:
	query = str(text)
	if _field != null and _field.text != query:
		_field.text = query
	_after_query()


func _after_query() -> void:
	_rebuild()
	highlight = 0 if not items.is_empty() else -1
	scroll = 0.0


func _ensure_field() -> void:
	if _field != null:
		return
	var field := LineEdit.new()
	field.name = "RadarPickField"
	field.placeholder_text = "SEARCH PLAYERS"
	field.max_length = 80
	field.add_theme_font_override("font", UiTheme.medium())
	UiTypography.apply(field, &"body")
	field.add_theme_color_override("font_color", UiTheme.color(&"text"))
	field.add_theme_color_override("font_placeholder_color", UiTheme.color(&"dim"))
	field.add_theme_color_override("caret_color", UiTheme.color(&"gold"))
	field.add_theme_stylebox_override("normal", _field_box(false))
	field.add_theme_stylebox_override("focus", _field_box(true))
	field.text_changed.connect(_on_text_changed)
	_screen.add_child(field)
	_field = field


static func _field_box(focused: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.06 if not focused else 0.09)
	box.set_corner_radius_all(6)
	var edge: Color = UiTheme.color(&"gold") if focused else Color(1, 1, 1, 0.12)
	box.border_color = Color(edge.r, edge.g, edge.b, 0.75 if focused else 0.12)
	box.set_border_width_all(1)
	box.content_margin_left = PAD
	box.content_margin_right = PAD
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	return box


func _on_text_changed(text: String) -> void:
	if not _open:
		return
	query = text
	_after_query()
	if _screen != null:
		_screen.queue_redraw()


func _rebuild() -> void:
	items = EntitySearch.players(query, [_viewed_id], MAX_ROWS)


func layout(vp: Vector2) -> Dictionary:
	var touch: bool = bool(_screen.touch) if _screen != null else false
	var bar_shown: bool = true
	if _screen != null and _screen.get("status_bar") != null:
		var status_bar = _screen.get("status_bar")
		bar_shown = bool(status_bar.shown())
	var body := WikiPickerChrome.body_rect(_screen, vp, bar_shown, false)
	var panel_w: float = minf(body.size.x, MAX_PANEL_W)
	var top: float = WikiPickerChrome.body_top(_screen, body, vp)
	var bottom: float = body.end.y
	var inner_w: float = maxf(panel_w - PAD * 2.0, 40.0)
	var hdr_h: float = HDR_TOUCH if touch else HDR_DESK
	var field_h: float = FIELD_TOUCH if touch else FIELD_DESK
	var row_h: float = ROW_TOUCH if touch else ROW_DESK
	var rows_h: float = float(items.size()) * row_h if not items.is_empty() else NOTE_H
	var desired: float = PAD + hdr_h + GAP + field_h + GAP + rows_h + GAP + FOOTER_H + PAD
	var panel_h: float = minf(desired, maxf(bottom - top, 80.0))
	var panel := WikiPickerChrome.centered_panel(body, top, panel_w, panel_h)
	var inner_x: float = panel.position.x + PAD
	var hdr_y: float = panel.position.y + PAD
	var close_w: float = 44.0 if touch else 34.0
	var close_rect := Rect2(inner_x + inner_w - close_w, hdr_y, close_w, hdr_h)
	var field_rect := Rect2(inner_x, hdr_y + hdr_h + GAP, inner_w, field_h)
	var list_top: float = field_rect.end.y + GAP
	var footer_y: float = panel.end.y - PAD - FOOTER_H
	var list_rect := Rect2(inner_x, list_top, inner_w,
		maxf(footer_y - GAP - list_top, 20.0))
	var max_scroll := maxf(float(items.size()) * row_h - list_rect.size.y, 0.0)
	scroll = clampf(scroll, 0.0, max_scroll)
	var rows: Array = []
	for i in range(items.size()):
		var full := Rect2(list_rect.position.x, list_rect.position.y + float(i) * row_h - scroll,
			list_rect.size.x, row_h)
		var entry: Dictionary = items[i]
		rows.append({"index": i, "id": str(entry.get("id", "")),
			"name": str(entry.get("name", "")), "caption": str(entry.get("caption", "")),
			"full_name": str(entry.get("full_name", "")),
			"matched_full_name": bool(entry.get("matched_full_name", false)),
			"full": full, "rect": full.intersection(list_rect)})
	if _field != null:
		_field.position = field_rect.position
		_field.size = field_rect.size
		_field.visible = _open
	return {
		"panel": panel, "inner_x": inner_x, "inner_w": inner_w, "hdr_y": hdr_y,
		"hdr_h": hdr_h, "close": close_rect, "field": field_rect, "list": list_rect,
		"footer_y": footer_y, "row_h": row_h, "rows": rows, "scroll": scroll,
		"max_scroll": max_scroll, "touch": touch, "query": query, "highlight": highlight,
	}


func paint(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	if not _open or screen == null:
		return
	_screen = screen
	var built := layout(vp)
	var panel: Rect2 = built["panel"]
	var usable: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	WikiPickerChrome.paint_scrim_and_panel(view, vp, panel, UiTheme.color(&"panel"), usable)
	WikiPickerChrome.paint_header(view, built, "COMPARE PLAYER", "✕",
		UiTheme.color(&"text"), screen.mouse)
	var list: Rect2 = built["list"]
	_paint_rows(view, built, list, screen.mouse)
	WikiPickerChrome.paint_track(view, list.position.x + list.size.x + 4.0, list,
		float(built["rows"].size()) * float(built["row_h"]), float(built["max_scroll"]),
		float(built["scroll"]))
	WikiPickerChrome.paint_footer(view, built, "Up / Down moves   Enter picks   Esc exits",
		UiTheme.color(&"dim"))


static func _paint_rows(view: WikiChromeView, built: Dictionary, list: Rect2,
		mouse: Vector2) -> void:
	if built["rows"].is_empty():
		var note := "TYPE PLAYER NAME" if str(built.get("query", "")) == "" else "NO PLAYERS MATCH"
		view.label(Vector2(list.position.x + 10.0, list.position.y + 22.0), note, &"caption", true,
			UiTheme.color(&"dim"))
		return
	var name_role: StringName = &"body"
	var cap_role: StringName = &"meta"
	var name_font: Font = UiTypography.font(name_role)
	var cap_font: Font = UiTypography.font(cap_role)
	for raw in built["rows"]:
		var row: Dictionary = raw
		var full: Rect2 = row["full"]
		if full.end.y <= list.position.y or full.position.y >= list.end.y:
			continue
		var hovered := full.has_point(mouse) and list.has_point(mouse)
		var on := int(row["index"]) == int(built.get("highlight", -1))
		if on:
			view.fill(Rect2(list.position.x, full.position.y, list.size.x, minf(full.size.y,
				list.end.y - full.position.y)), Color(UiTheme.color(&"gold"), 0.16))
		elif hovered:
			view.fill(Rect2(list.position.x, full.position.y, list.size.x, minf(full.size.y,
				list.end.y - full.position.y)), WikiRowPaint.chip(0.65))
		var baseline: float = full.position.y + full.size.y * 0.64
		if baseline - float(UiTypography.size(name_role)) < list.position.y \
				or baseline > list.end.y:
			continue
		var caption := str(row.get("caption", ""))
		var caption_w: float = WikiText.width(cap_font, caption, cap_role) + 14.0
		var room: float = maxf(list.size.x - 20.0 - caption_w, 20.0)
		var label_text := str(row.get("name", ""))
		var fitted := WikiChrome.fit(name_font, label_text, name_role, room)
		view.label(Vector2(list.position.x + 10.0, baseline), fitted, name_role, true,
			UiTheme.color(&"text"))
		_paint_detail(view, row, fitted, label_text, Vector2(list.position.x + 10.0, baseline),
			name_role, room, baseline)
		view.text_right(list.position.x + list.size.x - 8.0, baseline, caption, cap_role, true,
			UiTheme.color(&"soft"))


static func _paint_detail(view: WikiChromeView, row: Dictionary, fitted: String,
		label_text: String, at: Vector2, name_role: StringName, room: float,
		baseline: float) -> void:
	if not bool(row.get("matched_full_name", false)):
		return
	var full := str(row.get("full_name", "")).strip_edges()
	if full == "" or full.to_lower() == label_text.strip_edges().to_lower():
		return
	var name_w: float = ChromeRhythm.width(UiTypography.font(name_role), fitted, name_role)
	var remain: float = room - name_w
	if remain < 28.0:
		return
	var detail_role: StringName = &"caption"
	view.label(Vector2(at.x + name_w, baseline),
		WikiChrome.fit(UiTypography.font(detail_role), " · " + full, detail_role, remain),
		detail_role, true, UiTheme.color(&"dim"))


func button_at(p: Vector2) -> String:
	if not _open or _screen == null:
		return ""
	var built := layout(_screen.design_vp())
	if (built["close"] as Rect2).has_point(p):
		return "radar_pick:close"
	for raw in built["rows"]:
		var row: Dictionary = raw
		var rect: Rect2 = row["rect"]
		if rect.size.y > 0.0 and rect.has_point(p):
			return "radar_pick:pick:%s" % str(row.get("id", ""))
	if (built["field"] as Rect2).has_point(p):
		return ""
	if (built["panel"] as Rect2).has_point(p):
		return ""
	return "radar_pick:outside"


func press(screen: Object, rest: String) -> bool:
	if not _open:
		return false
	if rest == "close" or rest == "outside":
		close()
		screen.queue_redraw()
		return true
	if rest == "field":
		if _field != null:
			_field.grab_focus()
		return true
	if rest.begins_with("pick:"):
		select(screen, rest.substr(5))
		return true
	return false


func select(screen: Object, player_id: String) -> bool:
	if player_id == "" or screen == null:
		return false
	if screen.sync != null:
		screen.sync.set_radar_compare(player_id)
	close()
	screen.queue_redraw()
	return true


func scroll_by(delta: float) -> void:
	if not _open or _screen == null:
		return
	var built := layout(_screen.design_vp())
	scroll = clampf(scroll + delta, 0.0, float(built["max_scroll"]))


func key(code: int) -> bool:
	if not _open:
		return false
	if code == KEY_ESCAPE:
		close()
		if _screen != null:
			_screen.queue_redraw()
		return true
	if code == KEY_UP or code == KEY_DOWN:
		if items.is_empty():
			return true
		var step := -1 if code == KEY_UP else 1
		highlight = clampi(highlight + step, 0, items.size() - 1)
		_reveal()
		if _screen != null:
			_screen.queue_redraw()
		return true
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		if highlight >= 0 and highlight < items.size() and _screen != null:
			select(_screen, str((items[highlight] as Dictionary).get("id", "")))
		return true
	return false


func _reveal() -> void:
	if _screen == null or highlight < 0:
		return
	var built := layout(_screen.design_vp())
	var row_h: float = built["row_h"]
	var list: Rect2 = built["list"]
	var top: float = float(highlight) * row_h
	var bottom: float = top + row_h
	if top < scroll:
		scroll = top
	elif bottom > scroll + list.size.y:
		scroll = bottom - list.size.y
	scroll = clampf(scroll, 0.0, float(built["max_scroll"]))
