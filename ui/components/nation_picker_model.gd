class_name NationPickerModel
extends RefCounted

const SEARCH_H := 44.0
const GAP := FloorListMetrics.GAP
const TOP_FLOOR := 120.0
const EDGE := FloorListMetrics.EDGE_INSET
const PLACEHOLDER := "Search country or code"

static var _cache := {}


static func options(path: String) -> Array:
	var players := path.begins_with("players/")
	var key := "players" if players else "clubs"
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	for raw in MarketNationalities.rows():
		var row: Dictionary = raw
		var code := str(row.get("code", ""))
		var name := str(row.get("name", ""))
		if not players and code == "":
			continue
		var id := name if players else code
		var label := MarketNationalities.label(name if players else code)
		var flag: Texture2D = EntityLabel.flag(code) if code != "" else null
		out.append({"id": id, "name": name, "code": code, "label": label, "flag": flag})
	_cache[key] = out
	return out


static func filter(rows: Array, query: String) -> Array:
	var trimmed := query.strip_edges().to_lower()
	if trimmed == "":
		return rows
	var out: Array = []
	for raw in rows:
		var opt: Dictionary = raw
		var name := str(opt.get("name", "")).to_lower()
		var code := str(opt.get("code", "")).to_lower()
		if name.contains(trimmed) or (code != "" and code.begins_with(trimmed)):
			out.append(opt)
	return out


static func chosen_index(matched: Array, stored: String) -> int:
	for i in range(matched.size()):
		if MarketNationalities.same(stored, str((matched[i] as Dictionary).get("id", ""))):
			return i
	return -1


static func index_of_id(matched: Array, id: String) -> int:
	for i in range(matched.size()):
		if str((matched[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


static func fold(vp: Vector2, touch: bool) -> float:
	var fold_y := ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 12.0
	if touch and SoftKeyboard.shown():
		fold_y = minf(fold_y, vp.y - SoftKeyboard.height() - 12.0)
	return fold_y


static func place(anchor: Rect2, vp: Vector2, fold_y: float, count: int, touch: bool) -> Dictionary:
	var cap := mini(FloorListMetrics.VISIBLE_CAP, maxi(count, 1))
	var width := minf(anchor.size.x, maxf(vp.x - EDGE * 2.0, 1.0))
	var left := clampf(anchor.position.x, EDGE, maxf(EDGE, vp.x - width - EDGE))
	var below_room := fold_y - EDGE - (anchor.end.y + GAP)
	var above_room := (anchor.position.y - GAP) - TOP_FLOOR
	var fit_below := _fit(below_room, cap, touch)
	var fit_above := _fit(above_room, cap, touch)
	var above := fit_above > fit_below
	var rows := maxi(fit_above if above else fit_below, 1)
	var height := _total_h(rows, touch)
	var top := anchor.end.y + GAP if not above else anchor.position.y - GAP - height
	top = clampf(top, TOP_FLOOR, maxf(fold_y - EDGE - height, TOP_FLOOR))
	return {"rect": Rect2(Vector2(left, top), Vector2(width, height)), "rows": rows,
		"band": Rect2(Vector2(left, top), Vector2(width, SEARCH_H)),
		"list": Rect2(Vector2(left, top + SEARCH_H + GAP), Vector2(width, height - SEARCH_H - GAP))}


static func _fit(room: float, cap: int, touch: bool) -> int:
	for rows in range(cap, 0, -1):
		if _total_h(rows, touch) <= room + 0.01:
			return rows
	return 0


static func _total_h(rows: int, touch: bool) -> float:
	return SEARCH_H + GAP + FloorListMetrics.height_for(rows, touch)
