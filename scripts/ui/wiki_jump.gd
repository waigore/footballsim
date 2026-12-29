class_name WikiJump
extends RefCounted


const SECTIONS_H := 44.0
const ROW_TOUCH := 44.0
const ROW_DESK := 36.0
const PAD := 10.0
const GAP := 6.0
const MAX_PANEL_W := 560.0

var list_open := false
var scroll := 0.0
var _screen = null


static func section_count(page: Dictionary) -> int:
	var count := 0
	for raw in page.get("blocks", []):
		if str((raw as Dictionary).get("k", "")) == "section":
			count += 1
	return count


static func sections(screen: Object) -> Array:
	var out: Array = []
	if screen == null or screen.body == null:
		return out
	for raw in screen.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) != "section":
			continue
		var rect: Rect2 = row["rect"]
		out.append({"text": str(row.get("text", "")), "y": rect.position.y})
	return out


static func current_index(screen: Object, rows: Array) -> int:
	if rows.is_empty():
		return 0
	var scroll_y: float = screen.body.scroll if screen != null and screen.body != null else 0.0
	var index := 0
	for i in range(rows.size()):
		if float(rows[i]["y"]) <= scroll_y + 0.5:
			index = i
	return index


static func top_heading(screen: Object) -> String:
	var rows := sections(screen)
	if rows.is_empty():
		return ""
	return str(rows[current_index(screen, rows)]["text"])


func is_open() -> bool:
	return list_open


func open(screen: Object) -> bool:
	var rows := sections(screen)
	if rows.size() < 2:
		return false
	_screen = screen
	list_open = true
	scroll = 0.0
	if screen.get("interest") != null and screen.interest.is_open():
		screen.interest.close()
	if screen.get("picker") != null and screen.picker.is_open():
		screen.picker.close()
	if screen.get("search") != null:
		var search: SearchFocus = screen.search
		if search.state.open or search.focused:
			search.blur()
	return true


func close(screen: Object = null) -> void:
	list_open = false
	if screen != null:
		screen.queue_redraw()


func jump_to(screen: Object, index: int) -> bool:
	var rows := sections(screen)
	if index < 0 or index >= rows.size():
		return false
	list_open = false
	scroll = 0.0
	if screen.body != null:
		screen.body.scroll_to(float(rows[index]["y"]))
	screen.queue_redraw()
	return true


func scroll_by(delta: float) -> void:
	if not list_open or _screen == null:
		return
	var built := layout(_screen.design_vp())
	scroll = clampf(scroll + delta, 0.0, float(built["max_scroll"]))


func layout(vp: Vector2) -> Dictionary:
	var rows := sections(_screen)
	var touch: bool = bool(_screen.touch) if _screen != null else true
	var row_h: float = ROW_TOUCH if touch else ROW_DESK
	var compact := HudLayout.is_compact(vp)
	var has_strip := false
	if _screen != null and _screen.get("strip") != null:
		has_strip = not (_screen.strip as WikiPageStrip).chips.is_empty()
	var nav_h: float = WikiNavBand.height_at(_screen, vp)
	var body := WikiHeader.body_rect(vp, compact, touch, has_strip, nav_h, true,
		WikiHeader.crumbs_present(_screen))
	var panel_w: float = minf(body.size.x, MAX_PANEL_W)
	var content_h: float = float(rows.size()) * (row_h + GAP) - GAP if not rows.is_empty() \
		else 0.0
	var panel_h: float = minf(content_h + PAD * 2.0, body.size.y)
	var panel := Rect2(body.position.x + (body.size.x - panel_w) * 0.5, body.position.y,
		panel_w, maxf(panel_h, 80.0))
	var list := Rect2(panel.position.x + PAD, panel.position.y + PAD,
		maxf(panel.size.x - PAD * 2.0, 40.0), maxf(panel.size.y - PAD * 2.0, 40.0))
	var max_scroll := maxf(content_h - list.size.y, 0.0)
	scroll = clampf(scroll, 0.0, max_scroll)
	var items: Array = []
	for i in range(rows.size()):
		var y: float = list.position.y + float(i) * (row_h + GAP) - scroll
		var full := Rect2(list.position.x, y, list.size.x, row_h)
		items.append({
			"index": i, "text": str(rows[i]["text"]), "heading_y": float(rows[i]["y"]),
			"full": full, "rect": full.intersection(list),
		})
	return {
		"panel": panel, "list": list, "items": items, "row_h": row_h,
		"max_scroll": max_scroll, "content_h": content_h, "touch": touch, "body": body,
	}


func button_at(p: Vector2) -> String:
	if not list_open or _screen == null:
		return ""
	var built := layout(_screen.design_vp())
	for raw in built["items"]:
		var item: Dictionary = raw
		var rect: Rect2 = item["rect"]
		if rect.size.y > 0.0 and rect.has_point(p):
			return "jump:%d" % int(item["index"])
	if (built["panel"] as Rect2).has_point(p):
		return ""
	return "jump:outside"


static func paint_band(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	var rows := sections(screen)
	if rows.size() < 2:
		return
	var band := WikiNavBand.band_rect_at(screen, vp)
	var hovered := band.has_point(screen.mouse)
	view.fill(band, Color(1.0, 1.0, 1.0, 0.05) if not hovered else Color(1.0, 1.0, 1.0, 0.09))
	view.line(Vector2(band.position.x, band.end.y - 0.5),
		Vector2(band.end.x, band.end.y - 0.5), Color(1.0, 1.0, 1.0, 0.12), 1.0)
	var body_w: float = ResponsiveGrid.usable_width(vp)
	var x0: float = ResponsiveGrid.MARGIN
	var label: String = "SECTIONS · %s ▾" % str(rows[current_index(screen, rows)]["text"])
	view.label(Vector2(x0, band.position.y + band.size.y * 0.64),
		WikiChrome.fit(UiTheme.bold(), label, 11, maxf(body_w - 8.0, 20.0)), 11, true,
		WikiChrome.TEXT if hovered else WikiChrome.DIM)
	screen.buttons.append({"id": "jump:open", "rect": band})


func paint_list(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	if not list_open:
		return
	_screen = screen
	var built := layout(vp)
	var panel: Rect2 = built["panel"]
	var list: Rect2 = built["list"]
	var usable: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	view.fill(Rect2(0.0, panel.position.y, vp.x, maxf(usable - panel.position.y, 0.0)), UiTheme.color(&"scrim"))
	view.panel(panel, UiChrome.C_PANEL, 8, Color(1.0, 1.0, 1.0, 0.18), 1)
	var hover: Vector2 = screen.mouse
	for raw in built["items"]:
		var item: Dictionary = raw
		var full: Rect2 = item["full"]
		var rect: Rect2 = item["rect"]
		if rect.size.y <= 0.0:
			continue
		if full.has_point(hover) and list.has_point(hover):
			view.fill(rect, WikiRowPaint.chip(0.55))
		var baseline: float = full.position.y + full.size.y * 0.64
		if baseline < list.position.y + 2.0 or baseline > list.end.y:
			continue
		view.label(Vector2(list.position.x + 10.0, baseline),
			WikiChrome.fit(UiTheme.bold(), str(item["text"]), 12, list.size.x - 20.0), 12, true,
			WikiChrome.TEXT)
	var max_scroll: float = built["max_scroll"]
	if max_scroll > 0.01:
		var track := Rect2(panel.end.x - PAD + 2.0, list.position.y, 3.0, list.size.y)
		view.fill(track, Color(1.0, 1.0, 1.0, 0.07))
		var frac: float = clampf(list.size.y / maxf(float(built["content_h"]), 1.0), 0.08, 1.0)
		var thumb_h: float = maxf(track.size.y * frac, 12.0)
		var offset: float = clampf(scroll / maxf(max_scroll, 0.001), 0.0, 1.0)
		view.fill(Rect2(track.position.x, track.position.y + (track.size.y - thumb_h) * offset,
			3.0, thumb_h), Color(1.0, 1.0, 1.0, 0.34))
