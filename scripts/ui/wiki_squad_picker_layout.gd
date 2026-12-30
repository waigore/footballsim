class_name WikiSquadPickerLayout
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


static func build(screen: Object, state: Dictionary, scroll_in: float,
		vp: Vector2) -> Dictionary:
	var touch := false
	if screen != null:
		touch = bool(screen.touch)
	var compact := HudLayout.is_compact(vp)
	var has_strip := false
	if screen != null and screen.get("strip") != null:
		has_strip = not (screen.strip as WikiPageStrip).chips.is_empty()
	var nav_h: float = WikiNavBand.height_at(screen, vp) if screen != null else 0.0
	var body := WikiHeader.body_rect(vp, compact, touch, has_strip, nav_h, true,
		WikiHeader.crumbs_present(screen))
	var panel_w: float = minf(body.size.x, MAX_PANEL_W)
	var top: float = body.position.y
	if touch and _search_field_shown(screen):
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
	var built_items := _items(screen, state, touch, content.size.x)
	var content_h: float = float(built_items["height"])
	var max_scroll := maxf(content_h - content.size.y, 0.0)
	var scroll := clampf(scroll_in, 0.0, max_scroll)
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
		"items": built_items["items"], "touch": touch, "scroll": scroll,
	}


static func _search_field_shown(screen: Object) -> bool:
	if screen == null or screen.get("search") == null:
		return false
	var search: SearchFocus = screen.search
	return not bool(screen.touch) or search.field_shown()


static func _presets(x: float, y: float, w: float, h: float) -> Array:
	var out: Array = []
	var names := WikiSquadColumns.preset_names()
	var cell_w: float = (w - GAP * float(maxi(names.size() - 1, 0))) / float(maxi(names.size(), 1))
	for i in range(names.size()):
		out.append({"name": str(names[i]),
			"rect": Rect2(x + float(i) * (cell_w + GAP), y, cell_w, h)})
	return out


static func _items(screen: Object, state: Dictionary, touch: bool, width: float) -> Dictionary:
	var row_h: float = ROW_TOUCH if touch else ROW_DESK
	var selected := {}
	for id in state.get("columns", []):
		selected[str(id)] = true
	var cache := _cache(screen)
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
					items.append(_option(state, str(id), width, y, row_h, selected, cache))
					y += row_h
			continue
		for id in group["columns"]:
			items.append(_option(state, str(id), width, y, row_h, selected, cache))
			y += row_h
	return {"items": items, "height": y}


static func _cache(screen: Object) -> Dictionary:
	if screen == null:
		return {}
	var page: Variant = screen.get("page_data")
	if not (page is Dictionary):
		return {}
	var cache: Variant = (page as Dictionary).get("squad_cache", {})
	return cache as Dictionary if cache is Dictionary else {}


static func _option(state: Dictionary, id: String, width: float, y: float, h: float,
		selected: Dictionary, cache: Dictionary) -> Dictionary:
	var spec := WikiSquadColumns.spec(id)
	var pinned := WikiSquadColumns.PINNED.has(id)
	var hint := WikiSquadCache.hint_of(id, cache, state)
	return {
		"kind": "option", "id": id, "head": str(spec.get("head", "")), "hint": hint,
		"on": pinned or selected.has(id), "pinned": pinned, "rect": Rect2(0.0, y, width, h),
	}
