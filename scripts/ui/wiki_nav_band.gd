class_name WikiNavBand
extends RefCounted


const TAB_H := 40.0
const TAB_TOUCH_H := 44.0
const JUMP_H := 44.0


static func has_tabs_at(screen: Object, vp: Vector2) -> bool:
	if screen == null or not WikiTabs.desktop(vp):
		return false
	return WikiTabs.tabs_for(screen.page_data).size() >= 2


static func has_jump_at(screen: Object, vp: Vector2) -> bool:
	if screen == null or WikiTabs.desktop(vp):
		return false
	return WikiJump.section_count(screen.page_data) >= 2


static func _head(screen: Object, vp: Vector2) -> float:
	var compact := HudLayout.is_compact(vp)
	var touch: bool = bool(screen.touch) if screen != null else false
	var strip := false
	var full_name := ""
	if screen != null and screen.get("strip") != null:
		strip = not (screen.strip as WikiPageStrip).chips.is_empty()
	if screen != null and screen.get("page_data") is Dictionary:
		full_name = str((screen.get("page_data") as Dictionary).get("full_name", ""))
	return float(WikiHeader.metrics(vp, compact, touch, strip,
		WikiHeader.crumbs_present(screen), full_name)["head"])


static func _search_field(screen: Object, vp: Vector2) -> Rect2:
	if screen == null or screen.get("search") == null:
		return Rect2()
	var search: SearchFocus = screen.search
	if not bool(screen.touch):
		var right: float = screen.search_right() if search.available() else 0.0
		return SearchBand.field_rect(vp, false, right, false)
	if not search.field_shown():
		return Rect2()
	return SearchBand.field_over_band(vp)


static func top_at(screen: Object, vp: Vector2) -> float:
	var y := _head(screen, vp)
	if has_jump_at(screen, vp):
		var field := _search_field(screen, vp)
		if field.size.x > 0.0 and field.size.y > 0.0:
			y = maxf(y, field.end.y + 6.0)
	return y


static func band_rect_at(screen: Object, vp: Vector2) -> Rect2:
	if has_tabs_at(screen, vp):
		var h: float = TAB_TOUCH_H if bool(screen.touch) else TAB_H
		return Rect2(0.0, _head(screen, vp), vp.x, h)
	if has_jump_at(screen, vp):
		return Rect2(0.0, top_at(screen, vp), vp.x, JUMP_H)
	return Rect2()


static func height_at(screen: Object, vp: Vector2) -> float:
	if has_tabs_at(screen, vp):
		return TAB_TOUCH_H if bool(screen.touch) else TAB_H
	if has_jump_at(screen, vp):
		return maxf(top_at(screen, vp) - _head(screen, vp), 0.0) + JUMP_H
	return 0.0


static func height(screen: Object) -> float:
	if screen == null:
		return 0.0
	return height_at(screen, screen.design_vp())


static func paint(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	if has_tabs_at(screen, vp):
		WikiTabs.paint_bar(screen, view, vp)
	elif has_jump_at(screen, vp):
		WikiJump.paint_band(screen, view, vp)
