class_name WikiPageStrip
extends RefCounted


const H := 26.0
const GAP := 6.0
const MIN_W := 62.0
const PAD := 22.0
const SIZE := 12


var chips: Array = []
var rects: Array = []
var short := false
var layout_key := ""
var content_w := 0.0
var view_w := 0.0
var cell_h := H
var scroll := 0.0


func clear() -> void:
	chips = []
	rects = []
	short = false
	layout_key = ""
	content_w = 0.0
	view_w = 0.0
	cell_h = H
	scroll = 0.0


func rebuild(page: Dictionary, font: Font, width: float, height: float = H) -> void:
	chips = items(page)
	cell_h = maxf(height, H)
	layout_key = cache_key(page, width, chips.size(), cell_h)
	var built := layout(font, width, chips, cell_h)
	rects = built["rects"]
	short = bool(built["short"])
	content_w = float(built["content"])
	view_w = maxf(width, MIN_W)
	_focus()


func stale(page: Dictionary, width: float, height: float = -1.0) -> bool:
	var h: float = cell_h if height < 0.0 else maxf(height, H)
	return layout_key != "" and layout_key != cache_key(page, width, chips.size(), h)


static func cache_key(page: Dictionary, width: float, count: int, height: float = H) -> String:
	return "%s|%d|%d|%d" % [str(page.get("title", "")), int(round(width)), count,
		int(round(maxf(height, H)))]


static func items(page: Dictionary) -> Array:
	var out: Array = []
	for block in page.get("blocks", []):
		if bool((block as Dictionary).get("strip", false)):
			out.append_array(block.get("items", []))
	return out


static func _width_for(font: Font, text: String) -> float:
	var px := WikiChrome.text_size(SIZE)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + PAD


static func _total(font: Font, chips: Array, key: String) -> float:
	var sum := 0.0
	for chip in chips:
		sum += maxf(_width_for(font, str((chip as Dictionary).get(key, ""))), MIN_W) + GAP
	return sum - GAP


static func layout(font: Font, width: float, chips: Array, height: float = H) -> Dictionary:
	if chips.is_empty():
		return {"rects": [], "short": false, "content": 0.0}
	var usable: float = maxf(width, MIN_W)
	var short := _total(font, chips, "text") > usable
	var key := "short" if short else "text"
	var out: Array = []
	var x := 0.0
	for chip in chips:
		var w: float = clampf(_width_for(font, str((chip as Dictionary).get(key, ""))), MIN_W, usable)
		out.append(Rect2(x, 0.0, w, height))
		x += w + GAP
	return {"rects": out, "short": short, "content": maxf(x - GAP, 0.0)}


func max_scroll() -> float:
	return maxf(content_w - view_w, 0.0)


func overflows() -> bool:
	return content_w > view_w + 0.01


func scroll_by(delta: float) -> bool:
	if not overflows():
		return false
	var before := scroll
	scroll = clampf(scroll + delta, 0.0, max_scroll())
	return not is_equal_approx(before, scroll)


func _focus() -> void:
	scroll = 0.0
	var idx := -1
	for i in range(chips.size()):
		if str((chips[i] as Dictionary).get("accent", "")) != "":
			idx = i
			break
	if idx < 0 or idx >= rects.size():
		return
	var r: Rect2 = rects[idx]
	var want := 0.0
	if r.end.x > view_w:
		want = r.end.x - view_w + GAP
	if want > r.position.x:
		want = r.position.x
	scroll = clampf(want, 0.0, max_scroll())


static func label_for(font: Font, chip: Dictionary, width: float, short: bool) -> String:
	var text := str(chip.get("short" if short else "text", ""))
	return WikiChrome.fit(font, text, SIZE, width - PAD + 4.0)


static func paint(c: CanvasItem, font: Font, origin: Vector2, rects: Array, chips: Array,
		followed: Dictionary, mouse: Vector2, short: bool, scroll: float = 0.0,
		view_w: float = -1.0) -> void:
	for i in range(mini(rects.size(), chips.size())):
		var local: Rect2 = rects[i]
		var left := local.position.x - scroll
		if view_w >= 0.0 and (left + local.size.x <= 0.0 or left >= view_w):
			continue
		var rect := Rect2(origin.x + left, origin.y + local.position.y, local.size.x, local.size.y)
		var chip: Dictionary = chips[i]
		var accent := Color(str(chip["accent"])) if str(chip.get("accent", "")) != "" \
			else Color(0.35, 0.45, 0.5)
		var inside := view_w < 0.0 or (left >= 0.0 and left + local.size.x <= view_w)
		WikiChrome.chip(c, font, rect, label_for(font, chip, rect.size.x, short), accent,
			followed.has(str((chip.get("target", {}) as Dictionary).get("id", ""))),
			inside and rect.has_point(mouse))


static func doors(origin: Vector2, rects: Array, chips: Array, scroll: float = 0.0,
		view_w: float = -1.0) -> Array:
	var out: Array = []
	for i in range(mini(rects.size(), chips.size())):
		var target: Dictionary = (chips[i] as Dictionary).get("target", {})
		if target.is_empty():
			continue
		var local: Rect2 = rects[i]
		var x0 := local.position.x - scroll
		var x1 := x0 + local.size.x
		if view_w >= 0.0:
			if x1 <= 0.0 or x0 >= view_w:
				continue
			x0 = maxf(x0, 0.0)
			x1 = minf(x1, view_w)
		out.append({
			"id": "page:%s:%s" % [str(target.get("page", "")), str(target.get("id", ""))],
			"rect": Rect2(origin.x + x0, origin.y + local.position.y, x1 - x0, local.size.y),
		})
	return out
