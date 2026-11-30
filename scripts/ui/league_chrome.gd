class_name LeagueChrome
extends RefCounted


const HEADER := 58.0


const BAR_H := 52.0

const COMPACT_H := 620.0

const ROW_H := 26.0
const ROW_GAP := 5.0


const TAP_ROW_H := 48.0
const TAP_ROW_GAP := 6.0


static func plan_row_h(touch: bool) -> float:
	return TAP_ROW_H if touch else ROW_H


static func plan_row_gap(touch: bool) -> float:
	return TAP_ROW_GAP if touch else ROW_GAP


static func zone_color(band: String) -> Color:
	if band == "ucl" or band == "r16":
		return UiChrome.C_GOLD
	if band == "uel" or band == "kopo":
		return UiChrome.C_LIVE
	if band == "uecl":
		return Color(0.55, 0.72, 0.92)
	if band == "out":
		return Color(0.42, 0.44, 0.50)
	if band == "promotion":
		return Color(0.45, 0.85, 0.55)
	if band == "playoff":
		return Color(0.93, 0.68, 0.34)
	if band == "playout":
		return Color(0.86, 0.50, 0.36)
	if band == "relegation":
		return UiChrome.C_DANGER
	return UiChrome.C_DIM


static func pinned_door(c: CanvasItem, cache: Dictionary, item: Dictionary,
		fonts: Dictionary, vp: Vector2 = Vector2.ZERO) -> void:
	var rect: Rect2 = item["rect"]
	var bar := float(item.get("bar", 0.0))
	if bar > 0.0 and vp.y > 0.0:
		var band := Rect2(0.0, vp.y - bar, vp.x, bar)
		c.draw_rect(band, Color(0.012, 0.020, 0.026, 0.96))
		c.draw_rect(Rect2(band.position.x, band.position.y, band.size.x, 1.0), Color(1, 1, 1, 0.08))
	var kind := str(item["kind"])
	if kind == "band":
		c.draw_rect(rect, Color(0.012, 0.020, 0.026, 0.97))
		c.draw_rect(Rect2(rect.position.x, rect.end.y - 1.0, rect.size.x, 1.0),
			Color(1, 1, 1, 0.08))
	elif kind == "choice":
		var on := bool(item.get("selected", false))
		UiChrome.panel(c, cache, rect,
			UiChrome.C_GOLD.darkened(0.1) if on else UiChrome.C_PANEL_LIGHT, 6,
			UiChrome.C_GOLD if on else UiChrome.C_BORDER, 1)
		UiChrome.text_c(c, rect.get_center().x, rect.position.y + rect.size.y * 0.5 + 4.0,
			str(item["label"]), 10, Color(0.06, 0.06, 0.05) if on else UiChrome.C_SOFT, fonts["bold"])
	elif kind == "chip":
		UiChrome.chip(c, cache, rect, str(item["label"]), fonts["bold"])
	else:
		UiChrome.button(c, cache, rect, str(item["label"]), fonts["bold"],
			bool(item.get("primary", false)), -1, "", not bool(item.get("disabled", false)))


static func compact(vp: Vector2) -> bool:
	return vp.y < COMPACT_H


static func watch_pending(plan: Array) -> bool:
	for fx in plan:
		if int(fx.get("watched", 0)) == 1 and str(fx.get("status", "")) != "played":
			return true
	return false
