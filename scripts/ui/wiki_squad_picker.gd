class_name WikiSquadPicker
extends RefCounted


const PAD := 12.0
const GAP := 8.0
const HDR_DESK := 34.0
const HDR_TOUCH := 44.0
const ROW_DESK := 32.0
const ROW_TOUCH := 44.0
const TITLE_H := 28.0
const SUB_H := 24.0
const FOOTER_H := 18.0
const MAX_PANEL_W := 760.0

var state: Dictionary = {}
var scroll := 0.0
var _open := false
var _screen = null


func is_open() -> bool:
	return _open


func open(screen: Object, state_in: Dictionary = {}) -> void:
	_screen = screen
	_open = true
	scroll = 0.0
	state = state_in if not state_in.is_empty() else WikiSquadColumns.load()
	if state.is_empty():
		state = WikiSquadColumns.default_state()
	if screen == null:
		return
	if screen.get("interest") != null and screen.interest.is_open():
		screen.interest.close()
	if screen.get("jump") != null and screen.jump.is_open():
		screen.jump.close()
	if screen.get("search") != null:
		var search: SearchFocus = screen.search
		if search.state.open or search.focused:
			search.blur()


func close() -> void:
	_open = false


func scroll_by(delta: float) -> void:
	if not _open or _screen == null:
		return
	var built := layout(_screen.design_vp())
	scroll = clampf(scroll + delta, 0.0, float(built["max_scroll"]))


func press_preset(screen: Object, name: String) -> void:
	state = WikiSquadColumns.apply_preset(state, name)
	WikiSquadColumns.save(state)
	if screen != null and screen.sync != null:
		screen.sync.apply_squad_columns(state)
	screen.queue_redraw()


func press_column(screen: Object, id: String) -> void:
	if WikiSquadColumns.PINNED.has(id) or WikiSquadColumns.spec(id).is_empty():
		return
	state = WikiSquadColumns.toggle(state, id)
	WikiSquadColumns.save(state)
	if screen != null and screen.sync != null:
		screen.sync.apply_squad_columns(state)
	screen.queue_redraw()


func button_at(p: Vector2) -> String:
	if not _open or _screen == null:
		return ""
	var built := layout(_screen.design_vp())
	if (built["close"] as Rect2).has_point(p):
		return "squadpick:close"
	for raw in built["presets"]:
		var preset: Dictionary = raw
		if (preset["rect"] as Rect2).has_point(p):
			return "squadpick:preset:%s" % str(preset["name"])
	for raw in built["items"]:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "option":
			continue
		if bool(item.get("pinned", false)):
			continue
		if (item["rect"] as Rect2).has_point(p):
			return "squadpick:col:%s" % str(item["id"])
	if (built["panel"] as Rect2).has_point(p):
		return ""
	return "squadpick:outside"


func layout(vp: Vector2) -> Dictionary:
	var touch := false
	if _screen != null:
		touch = bool(_screen.touch)
	var compact := HudLayout.is_compact(vp)
	var has_strip := false
	if _screen != null and _screen.get("strip") != null:
		has_strip = not (_screen.strip as WikiPageStrip).chips.is_empty()
	var nav_h: float = WikiNavBand.height_at(_screen, vp) if _screen != null else 0.0
	var body := WikiHeader.body_rect(vp, compact, touch, has_strip, nav_h)
	var panel_w: float = minf(body.size.x, MAX_PANEL_W)
	var top: float = body.position.y
	if touch and _search_field_shown():
		top = maxf(top, SearchBand.field_over_band(vp).end.y + GAP)
	var bottom: float = body.end.y
	var panel := Rect2(body.position.x + (body.size.x - panel_w) * 0.5, top, panel_w,
		maxf(bottom - top, 80.0))
	var inner_x := panel.position.x + PAD
	var inner_w: float = maxf(panel.size.x - PAD * 2.0, 40.0)
	var hdr_h: float = HDR_TOUCH if touch else HDR_DESK
	var hdr_y := panel.position.y + PAD
	var close_w: float = 84.0 if touch else 68.0
	var close_rect := Rect2(inner_x + inner_w - close_w, hdr_y, close_w, hdr_h)
	var preset_h: float = HDR_TOUCH if touch else HDR_DESK
	var presets_y := hdr_y + hdr_h + GAP
	var presets := _presets(inner_x, presets_y, inner_w, preset_h)
	var footer_y := panel.end.y - PAD - FOOTER_H
	var content := Rect2(inner_x, presets_y + preset_h + GAP, maxf(inner_w - 8.0, 20.0),
		maxf(footer_y - GAP - (presets_y + preset_h + GAP), 20.0))
	var built_items := _items(touch, content.size.x)
	var content_h: float = float(built_items["height"])
	var max_scroll := maxf(content_h - content.size.y, 0.0)
	scroll = clampf(scroll, 0.0, max_scroll)
	for raw in built_items["items"]:
		var item: Dictionary = raw
		var local: Rect2 = item["rect"]
		var full := Rect2(content.position.x,
			content.position.y + local.position.y - scroll, local.size.x, local.size.y)
		item["full"] = full
		item["rect"] = full.intersection(content)
	return {
		"panel": panel, "inner_x": inner_x, "inner_w": inner_w, "hdr_h": hdr_h,
		"hdr_y": hdr_y, "close": close_rect, "presets": presets, "content": content,
		"content_h": content_h, "max_scroll": max_scroll, "footer_y": footer_y,
		"items": built_items["items"], "touch": touch,
	}


func _search_field_shown() -> bool:
	if _screen == null or _screen.get("search") == null:
		return false
	var search: SearchFocus = _screen.search
	return not bool(_screen.touch) or search.field_shown()


func _presets(x: float, y: float, w: float, h: float) -> Array:
	var out: Array = []
	var names := WikiSquadColumns.preset_names()
	var cell_w: float = (w - GAP * float(maxi(names.size() - 1, 0))) / float(maxi(names.size(), 1))
	for i in range(names.size()):
		out.append({"name": str(names[i]),
			"rect": Rect2(x + float(i) * (cell_w + GAP), y, cell_w, h)})
	return out


func _items(touch: bool, width: float) -> Dictionary:
	var row_h: float = ROW_TOUCH if touch else ROW_DESK
	var selected := {}
	for id in state.get("columns", []):
		selected[str(id)] = true
	var cache := _cache()
	var items: Array = []
	var y := 0.0
	for raw in WikiSquadColumns.groups():
		var group: Dictionary = raw
		items.append({"kind": "title", "text": str(group["title"]),
			"rect": Rect2(0.0, y, width, TITLE_H)})
		y += TITLE_H
		if str(group["key"]) == "detail":
			for raw_sub in WikiSquadColumns.detailed_groups():
				var sub: Dictionary = raw_sub
				items.append({"kind": "sub", "text": str(sub["title"]),
					"rect": Rect2(0.0, y, width, SUB_H)})
				y += SUB_H
				for id in sub["columns"]:
					items.append(_option(str(id), width, y, row_h, selected, cache))
					y += row_h
			continue
		for id in group["columns"]:
			items.append(_option(str(id), width, y, row_h, selected, cache))
			y += row_h
	return {"items": items, "height": y}


func _cache() -> Dictionary:
	if _screen == null:
		return {}
	var page: Variant = _screen.get("page_data")
	if not (page is Dictionary):
		return {}
	var cache: Variant = (page as Dictionary).get("squad_cache", {})
	return cache as Dictionary if cache is Dictionary else {}


func _option(id: String, width: float, y: float, h: float, selected: Dictionary,
		cache: Dictionary) -> Dictionary:
	var spec := WikiSquadColumns.spec(id)
	var pinned := WikiSquadColumns.PINNED.has(id)
	var hint := WikiSquad.hint_of(id, cache, state)
	return {
		"kind": "option", "id": id, "head": str(spec.get("head", "")), "hint": hint,
		"on": pinned or selected.has(id), "pinned": pinned, "rect": Rect2(0.0, y, width, h),
	}


func paint(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	_screen = screen
	var built := layout(vp)
	var panel: Rect2 = built["panel"]
	var usable: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	view.fill(Rect2(0.0, panel.position.y, vp.x, maxf(usable - panel.position.y, 0.0)), UiTheme.color(&"scrim"))
	view.panel(panel, UiChrome.C_PANEL, 8, Color(1.0, 1.0, 1.0, 0.18), 1)
	var inner_x: float = built["inner_x"]
	var hdr_y: float = built["hdr_y"]
	var hdr_h: float = built["hdr_h"]
	view.label(Vector2(inner_x + 2.0, hdr_y + hdr_h * 0.64), "SQUAD COLUMNS", 13, true,
		WikiChrome.TEXT)
	var close_rect: Rect2 = built["close"]
	view.button(close_rect, "CLOSE", 12, close_rect.has_point(screen.mouse), false)
	_paint_presets(view, built, WikiSquadColumns.preset_of(state), screen.mouse)
	var content: Rect2 = built["content"]
	_paint_rows(view, built, content, screen.mouse)
	_paint_track(view, built, content)
	var footer: String = "Changes apply and save at once  ·  outside press or Esc closes"
	view.label(Vector2(inner_x, float(built["footer_y"]) + 12.0),
		WikiChrome.fit(UiTheme.medium(), footer, 10, maxf(float(built["inner_w"]) - 8.0, 20.0)),
		10, false, WikiChrome.DIM)


func _paint_presets(view: WikiChromeView, built: Dictionary, active: String,
		hover: Vector2) -> void:
	for raw in built["presets"]:
		var preset: Dictionary = raw
		var rect: Rect2 = preset["rect"]
		var name := str(preset["name"])
		var on := active == name.to_upper()
		var hovered := rect.has_point(hover)
		var colour: Color = Color(UiTheme.color(&"gold"), 0.18) if on \
			else WikiRowPaint.chip(hovered)
		var border: Color = Color(UiTheme.color(&"gold"), 0.65) if on \
			else Color(1.0, 1.0, 1.0, 0.10)
		view.panel(rect, colour, 6, border, 1)
		var ink: Color = UiTheme.color(&"gold") if on \
			else (WikiChrome.TEXT if hovered else WikiChrome.DIM)
		view.text_center(rect.get_center().x, rect.position.y + rect.size.y * 0.64,
			name.to_upper(), 11, true, ink)


func _paint_rows(view: WikiChromeView, built: Dictionary, content: Rect2,
		hover: Vector2) -> void:
	var font: Font = UiTheme.bold()
	for raw in built["items"]:
		var item: Dictionary = raw
		var full: Rect2 = item["full"]
		if full.end.y <= content.position.y or full.position.y >= content.end.y:
			continue
		var kind := str(item["kind"])
		if kind == "title" or kind == "sub":
			var title_baseline: float = full.position.y + full.size.y * 0.72
			if title_baseline - 10.0 < content.position.y or title_baseline > content.end.y:
				continue
			var size: int = 11 if kind == "title" else 10
			var title_ink: Color = UiTheme.color(&"gold") if kind == "title" \
				else WikiChrome.DIM
			view.label(Vector2(content.position.x, title_baseline),
				WikiChrome.fit(font, str(item["text"]), size, content.size.x), size, true,
				title_ink)
			continue
		if full.has_point(hover) and content.has_point(hover):
			view.fill(full.intersection(content), WikiRowPaint.chip(0.55))
		_paint_option(view, item, full, content, font)


func _paint_option(view: WikiChromeView, item: Dictionary, full: Rect2, content: Rect2,
		font: Font) -> void:
	var baseline: float = full.position.y + full.size.y * 0.64
	if baseline < content.position.y + 2.0 or baseline > content.end.y:
		return
	var pinned := bool(item.get("pinned", false))
	var on := bool(item.get("on", false))
	var right_text: String = "PINNED · ON" if pinned else ("[x]" if on else "[ ]")
	var right_w: float = font.get_string_size(right_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		ChromeDensity.read_size(11)).x + 14.0
	var room: float = maxf(content.size.x - 24.0 - right_w, 10.0)
	var head := WikiChrome.fit(font, str(item["head"]), 11, room)
	var head_ink: Color = WikiChrome.DIM if pinned else WikiChrome.TEXT
	view.label(Vector2(content.position.x + 10.0, baseline), head, 11, true, head_ink)
	var hint := str(item.get("hint", ""))
	if hint != "":
		var used: float = font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1,
			ChromeDensity.read_size(11)).x
		if used + 16.0 < room:
			view.label(Vector2(content.position.x + 10.0 + used + 10.0, baseline),
				WikiChrome.fit(UiTheme.medium(), hint, 9, room - used - 12.0), 9, false,
				WikiChrome.DIM)
	var state_ink: Color = UiTheme.color(&"gold") if on and not pinned else WikiChrome.DIM
	view.text_right(content.position.x + content.size.x - 8.0, baseline, right_text, 11,
		true, state_ink)


func _paint_track(view: WikiChromeView, built: Dictionary, content: Rect2) -> void:
	var max_scroll: float = built["max_scroll"]
	if max_scroll <= 0.01:
		return
	var track := Rect2(content.position.x + content.size.x + 4.0, content.position.y,
		3.0, content.size.y)
	view.fill(track, Color(1.0, 1.0, 1.0, 0.07))
	var frac: float = clampf(content.size.y / maxf(float(built["content_h"]), 1.0), 0.08, 1.0)
	var thumb_h: float = maxf(track.size.y * frac, 12.0)
	var offset: float = clampf(scroll / maxf(max_scroll, 0.001), 0.0, 1.0)
	view.fill(Rect2(track.position.x, track.position.y + (track.size.y - thumb_h) * offset,
		3.0, thumb_h), Color(1.0, 1.0, 1.0, 0.34))
