class_name WikiPickerChrome
extends RefCounted


const PAD := 12.0
const GAP := 8.0
const HDR_DESK := 34.0
const HDR_TOUCH := 44.0
const ROW_DESK := 32.0
const ROW_TOUCH := 44.0
const FOOTER_H := 18.0


static func search_field_shown(screen: Object) -> bool:
	if screen == null or screen.get("search") == null:
		return false
	var search: SearchFocus = screen.search
	return not bool(screen.touch) or search.field_shown()


static func body_rect(screen: Object, vp: Vector2, bar_shown: bool,
		has_crumbs: bool, default_touch: bool = false) -> Rect2:
	var touch := default_touch
	if screen != null:
		touch = bool(screen.touch)
	var compact := HudLayout.is_compact(vp)
	var has_strip := false
	if screen != null and screen.get("strip") != null:
		has_strip = not (screen.strip as WikiPageStrip).chips.is_empty()
	var nav_h: float = WikiNavBand.height_at(screen, vp) if screen != null else 0.0
	var full_name := ""
	if screen != null and screen.get("page_data") is Dictionary:
		full_name = str((screen.get("page_data") as Dictionary).get("full_name", ""))
	return WikiHeader.body_rect(vp, compact, touch, has_strip, nav_h, bar_shown,
		has_crumbs, full_name)


static func body_top(screen: Object, body: Rect2, vp: Vector2) -> float:
	var top: float = body.position.y
	if screen != null and bool(screen.touch) and search_field_shown(screen):
		top = maxf(top, SearchBand.field_over_band(vp).end.y + GAP)
	return top


static func centered_panel(body: Rect2, top: float, panel_w: float,
		panel_h: float) -> Rect2:
	var x: float = body.position.x + (body.size.x - panel_w) * 0.5
	return Rect2(x, top, panel_w, maxf(panel_h, 80.0))


static func dismiss_overlays(screen: Object, close_jump: bool, close_picker: bool) -> void:
	if screen == null:
		return
	if screen.get("interest") != null and screen.interest.is_open():
		screen.interest.close()
	if close_jump and screen.get("jump") != null and screen.jump.is_open():
		screen.jump.close()
	if close_picker and screen.get("picker") != null and screen.picker.is_open():
		screen.picker.close()
	if screen.get("search") != null:
		var search: SearchFocus = screen.search
		if search.state.open or search.focused:
			search.blur()


static func paint_scrim_and_panel(view: WikiChromeView, vp: Vector2, panel: Rect2,
		surface: Color, usable: float) -> void:
	view.fill(Rect2(0.0, panel.position.y, vp.x, maxf(usable - panel.position.y, 0.0)),
		UiTheme.color(&"scrim"))
	view.panel(panel, surface, 8, Color(1.0, 1.0, 1.0, 0.18), 1)


static func paint_header(view: WikiChromeView, built: Dictionary, title: String,
		close_label: String, ink: Color, hover: Vector2) -> void:
	var inner_x: float = built["inner_x"]
	var hdr_y: float = built["hdr_y"]
	var hdr_h: float = built["hdr_h"]
	view.label(Vector2(inner_x + 2.0, hdr_y + hdr_h * 0.64), title, &"section", true, ink)
	var close_rect: Rect2 = built["close"]
	view.button(close_rect, close_label, &"label", close_rect.has_point(hover), false)


static func paint_footer(view: WikiChromeView, built: Dictionary, footer: String,
		ink: Color) -> void:
	var footer_role: StringName = &"caption"
	view.label(Vector2(float(built["inner_x"]), float(built["footer_y"]) + 12.0),
		WikiChrome.fit(UiTypography.font(footer_role), footer, footer_role,
			maxf(float(built["inner_w"]) - 8.0, 20.0)),
		footer_role, false, ink)


static func paint_track(view: WikiChromeView, x: float, content: Rect2, content_h: float,
		max_scroll: float, scroll: float) -> void:
	if max_scroll <= 0.01:
		return
	var track := Rect2(x, content.position.y, 3.0, content.size.y)
	view.fill(track, Color(1, 1, 1, 0.07))
	var frac: float = clampf(content.size.y / maxf(content_h, 1.0), 0.08, 1.0)
	var thumb_h: float = maxf(track.size.y * frac, 12.0)
	var offset: float = clampf(scroll / maxf(max_scroll, 0.001), 0.0, 1.0)
	view.fill(Rect2(track.position.x, track.position.y + (track.size.y - thumb_h) * offset,
		3.0, thumb_h), Color(1, 1, 1, 0.34))
