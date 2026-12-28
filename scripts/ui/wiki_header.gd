class_name WikiHeader
extends RefCounted


const HEADER := 168.0

const DOOR_Y := 8.0
const DOOR_W := 104.0
const DESKTOP_DOOR_H := 34.0
const COMPACT_DOOR_Y := 4.0
const COMPACT_DOOR_H := 32.0
const CRUMB_H := 22.0
const HEAD_PAD := 4.0
const TITLE_SIZE := 13
const BAND_LEAD := 12.0
const CLOSE_W := 44.0


static func _backdrop() -> Color:
	return Color(0.012, 0.020, 0.026, 0.985)


static func _edge() -> Color:
	return Color(0, 0, 0, 0.5)


static func metrics(vp: Vector2, compact: bool, touch: bool, has_strip: bool) -> Dictionary:
	var width: float = minf(vp.x - 48.0, 1160.0)
	if not compact:
		return {
			"compact": false, "head": HEADER, "width": width,
			"door_y": DOOR_Y, "door_h": UiChrome.TAP_H if touch else DESKTOP_DOOR_H,
			"title_y": 108.0, "eyebrow_gap": 38.0, "sub_gap": 18.0, "title": true,
			"strip_y": 0.0,
		}
	var door_h: float = UiChrome.TAP_H if touch else COMPACT_DOOR_H
	var door_bottom: float = COMPACT_DOOR_Y + door_h
	var strip_y := COMPACT_DOOR_Y if has_strip else 0.0
	return {
		"compact": true, "head": door_bottom + HEAD_PAD, "width": width,
		"door_y": COMPACT_DOOR_Y, "door_h": door_h,
		"title_y": door_bottom - door_h * 0.5 + 5.0, "eyebrow_gap": 0.0, "sub_gap": 0.0,
		"title": false, "strip_y": strip_y,
	}


static func strip_band(vp: Vector2, touch: bool) -> Rect2:
	var door_h: float = UiChrome.TAP_H if touch else COMPACT_DOOR_H
	var left: float = 24.0 + DOOR_W + BAND_LEAD
	if touch:
		var search_door: Rect2 = SearchBand.door_rect(vp)
		if search_door.size.x > 0.0:
			left = maxf(left, search_door.end.x + BAND_LEAD)
	var right: float = vp.x - 68.0 - BAND_LEAD
	return Rect2(left, COMPACT_DOOR_Y, maxf(right - left, 40.0), door_h)


static func footer_baseline(vp: Vector2) -> float:
	return ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 14.0


static func body_rect(vp: Vector2, compact: bool, touch := false, has_strip := false,
		nav_h := 0.0) -> Rect2:
	var m := metrics(vp, compact, touch, has_strip)
	var w: float = m["width"]
	var head: float = float(m["head"]) + nav_h
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	return Rect2((vp.x - w) * 0.5, head, w, maxf(floor_y - head - 34.0, 40.0))


static func compact(screen: WikiScreen) -> bool:
	return HudLayout.is_compact(screen.design_vp())


static func body_for(screen: WikiScreen) -> Rect2:
	return body_rect(screen.design_vp(), compact(screen), screen.touch,
		not screen.strip.chips.is_empty(), WikiNavBand.height(screen))


static func reading_left(vp: Vector2, back: Rect2) -> float:
	var left: float = back.end.x + BAND_LEAD
	var door: Rect2 = SearchBand.door_rect(vp)
	if door.size.x > 0.0:
		left = maxf(left, door.end.x + BAND_LEAD)
	return left


static func _door(screen: WikiScreen, id: String, r: Rect2) -> void:
	screen.buttons.append({"id": id, "rect": r})


static func paint(screen: WikiScreen) -> void:
	var vp: Vector2 = screen.design_vp()
	var is_phone: bool = compact(screen)
	var strip: WikiPageStrip = screen.strip
	var chips: Array = strip.chips
	var trail: Array = screen.crumb_pages()
	var followed: Dictionary = screen.body.followed if screen.body != null else {}
	var m := metrics(vp, is_phone, screen.touch, not chips.is_empty())
	screen.buttons.clear()
	screen.hints.clear()
	screen.names.clear()
	if screen.body != null:
		screen.body.mouse = screen.mouse
	var view: WikiChromeView = screen.chrome
	var palette: Dictionary = screen.page_data.get("palette", WikiClubPalette.neutral())
	var themed := bool(palette.get("themed", false))
	var bar: Color = palette.get("bar", UiTokens.C_GOLD)
	var wash: Color = palette.get("wash", UiTokens.C_BG)
	var br := body_for(screen)
	view.begin()
	view.fill(Rect2(Vector2.ZERO, vp), _backdrop())
	if themed:
		view.fill(Rect2(0, 0, vp.x, 4), bar)
		view.fill(Rect2(0, 4, vp.x, maxf(float(m["head"]) - 10.0, 0.0)), wash)
	else:
		view.fill(Rect2(0, 0, vp.x, 3), _edge())
	view.fill(Rect2(0, vp.y - 3, vp.x, 3), _edge())
	var back_rect := Rect2(24.0, float(m["door_y"]), DOOR_W, float(m["door_h"]))
	var close_rect := Rect2(vp.x - 68.0, back_rect.position.y, CLOSE_W, back_rect.size.y)
	var band := Rect2()
	if is_phone and not chips.is_empty():
		band = strip_band(vp, screen.touch)
		view.strip(band.position, strip.rects, chips, strip.short, strip.scroll, band.size.x,
			followed, screen.mouse)
		_cover_band(view, vp, band, wash if themed else _backdrop())
	view.button(back_rect, "‹  BACK", 13, back_rect.has_point(screen.mouse), false)
	_door(screen, "back", back_rect)
	view.button(close_rect, "✕", 13, close_rect.has_point(screen.mouse), false)
	_door(screen, "close", close_rect)
	var follow := WikiInterest.door(screen.current(), LeagueSeason.active, vp, back_rect,
		close_rect, is_phone)
	if not follow.is_empty():
		WikiInterest.show(view, follow["rect"], str(follow["text"]),
			bool(follow["followed"]), (follow["rect"] as Rect2).has_point(screen.mouse), is_phone)
		_door(screen, str(follow["id"]), follow["rect"])
	var reading_right: float = (follow["rect"] as Rect2).position.x - 12.0 if not follow.is_empty() \
		else close_rect.position.x - 12.0
	if not is_phone:
		_title_block(screen, view, 24.0, m, palette)
		_crumbs(screen, view, trail, float(m["title_y"]) + 16.0)
	elif not chips.is_empty():
		for door in WikiPageStrip.doors(band.position, strip.rects, chips, strip.scroll,
				band.size.x):
			_door(screen, str(door["id"]), door["rect"])
	else:
		_reading(screen, view, reading_left(vp, back_rect), reading_right,
			(back_rect.position.y + back_rect.size.y * 0.5) + 4.0, trail, palette)
	var divider := Color(bar, 0.32) if themed else Color(1, 1, 1, 0.07)
	view.line(Vector2(br.position.x, float(m["head"]) - 6.0),
		Vector2(br.position.x + br.size.x, float(m["head"]) - 6.0), divider, 1)
	WikiNavBand.paint(screen, view, vp)
	_furniture(screen, view, vp, br, palette)
	view.end()
	if screen.search_layer != null:
		screen.search.settle()


static func _cover_band(view: WikiChromeView, vp: Vector2, band: Rect2,
		cover: Color) -> void:
	if band.position.x > 0.0:
		view.fill(Rect2(0.0, band.position.y, band.position.x, band.size.y), cover)
	if band.end.x < vp.x:
		view.fill(Rect2(band.end.x, band.position.y, vp.x - band.end.x, band.size.y), cover)


static func _reading(screen: WikiScreen, view: WikiChromeView, left: float, right: float,
		baseline: float, trail: Array, palette: Dictionary) -> void:
	var x := left
	for i in range(trail.size()):
		var entry: Dictionary = trail[i]
		var label := WikiModel.label(str(entry["page"]), str(entry["id"]))
		var w: float = maxf(46.0, screen.f_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT,
			-1, 11).x + 22.0)
		if x + w > right:
			return
		var r := Rect2(x, baseline - 16.0, w, CRUMB_H)
		var hovered := r.has_point(screen.mouse)
		view.panel(r, WikiChrome.PANEL_LIGHT if hovered else WikiChrome.PANEL, 6,
			Color(1, 1, 1, 0.12 if hovered else 0.06), 1)
		view.label(Vector2(x + 11.0, baseline - 1.0), label, 11, true,
			WikiChrome.TEXT if hovered else WikiChrome.DIM)
		_door(screen, "crumb:%d" % i, r)
		x += w + 6.0
	var room: float = right - x - 2.0
	if room <= 40.0:
		return
	var title_x := x + 2.0
	if bool(palette.get("themed", false)) and room - 12.0 >= 40.0:
		view.fill(Rect2(x + 2.0, baseline - 14.0, 4.0, 18.0), palette.get("bar", UiTokens.C_GOLD))
		view.fill(Rect2(x + 6.0, baseline - 14.0, 4.0, 18.0),
			palette.get("secondary", UiTokens.C_PANEL_LIGHT))
		title_x += 12.0
		room -= 12.0
	var title := str(screen.page_data.get("title", ""))
	var size := 11 if not trail.is_empty() else TITLE_SIZE
	var ink: Color = WikiChrome.GOLD if not trail.is_empty() else WikiChrome.TEXT
	view.label(Vector2(title_x, baseline), WikiChrome.fit(screen.f_bold, title, size, room),
		size, true, ink)


static func _title_block(screen: WikiScreen, view: WikiChromeView, x: float, m: Dictionary,
		palette: Dictionary) -> void:
	var title_y: float = m["title_y"]
	var themed := bool(palette.get("themed", false))
	var ink: Color = palette.get("ink", UiTokens.C_GOLD)
	view.label(Vector2(x, title_y - float(m["eyebrow_gap"])),
		str(screen.page_data.get("eyebrow", "")), 10, true, ink)
	var tex: Texture2D = screen.page_data.get("flag", null) as Texture2D
	var lead := 0.0
	if tex != null:
		var box := EntityLabel.flag_box(26.0)
		view.flag(Rect2(x, title_y - box.y, box.x, box.y), tex)
		lead = box.x + 8.0
	var title_offset := 12.0
	if themed:
		view.fill(Rect2(x + lead, title_y - 30.0, 5.0, 34.0), palette.get("bar", UiTokens.C_GOLD))
		view.fill(Rect2(x + lead + 5.0, title_y - 30.0, 5.0, 34.0),
			palette.get("secondary", UiTokens.C_PANEL_LIGHT))
		title_offset = 16.0
	else:
		view.fill(Rect2(x + lead, title_y - 28.0, 3, 28), ink)
	var title := str(screen.page_data.get("title", ""))
	view.label(Vector2(x + lead + title_offset, title_y), title, 34, true, WikiChrome.TEXT)
	if str(screen.current().get("page", "")) == WikiModel.TEAM:
		screen.names.add(InterestNames.strip(screen.f_bold, title,
			x + lead + title_offset, title_y, 34), str(screen.current().get("id", "")))
	elif str(screen.current().get("page", "")) == WikiModel.PLAYER:
		screen.names.add_player(
			InterestNames.strip(screen.f_bold, title, x + lead + title_offset, title_y, 34),
			str(screen.current().get("id", "")))
	_subtitle(screen, view, x + lead + title_offset, title_y + float(m["sub_gap"]))


static func _subtitle(screen: WikiScreen, view: WikiChromeView, sub_x: float, y: float) -> void:
	var sub := str(screen.page_data.get("subtitle", ""))
	view.label(Vector2(sub_x, y), sub, 10, false, WikiChrome.DIM)
	if LeagueLedger.bound():
		return
	var snap := str(screen.page_data.get("snapshot", ""))
	if snap == "":
		return
	var label := FixtureCalendar.day_label(snap)
	var at := Vector2(sub_x + DateHints.width(screen.f_med, sub, 10), y)
	view.label(at, label, 10, false, WikiChrome.DIM)
	screen.hints.add(DateHints.strip(screen.f_med, label, at, 10), snap)


static func _crumbs(screen: WikiScreen, view: WikiChromeView, trail: Array, y: float) -> void:
	var x := 24.0
	for i in range(trail.size()):
		var entry: Dictionary = trail[i]
		var label := WikiModel.label(str(entry["page"]), str(entry["id"]))
		var w: float = maxf(46.0, screen.f_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 22.0)
		var r := Rect2(x, y - 18.0, w, 24.0)
		var hovered := r.has_point(screen.mouse)
		view.panel(r, WikiChrome.PANEL_LIGHT if hovered else WikiChrome.PANEL, 6,
			Color(1, 1, 1, 0.12 if hovered else 0.06), 1)
		view.label(Vector2(x + 11.0, y - 1.0), label, 11, true,
			WikiChrome.TEXT if hovered else WikiChrome.DIM)
		_door(screen, "crumb:%d" % i, r)
		x += w + 6.0
	if not trail.is_empty():
		view.label(Vector2(x + 2.0, y - 1.0), str(screen.page_data.get("title", "")), 10, true,
			WikiChrome.GOLD)


static func _furniture(screen: WikiScreen, view: WikiChromeView, vp: Vector2, br: Rect2,
		palette: Dictionary = {}) -> void:
	var body = screen.body
	var can_scroll := body != null and body.max_scroll() > 0.0
	if can_scroll:
		var track := Rect2(br.position.x + br.size.x + 6.0, br.position.y, 3.0, br.size.y)
		var frac: float = clampf(body.size.y / maxf(body.content_height(), 1.0), 0.06, 1.0)
		var offset: float = clampf(body.scroll / maxf(body.max_scroll(), 0.001), 0.0, 1.0)
		var h: float = track.size.y * frac
		var thumb := Color(palette.get("bar", UiTokens.C_GOLD), 0.55) \
			if bool(palette.get("themed", false)) else Color(1, 1, 1, 0.22)
		view.fill(track, Color(1, 1, 1, 0.05))
		view.fill(Rect2(track.position.x, track.position.y + (track.size.y - h) * offset, 3.0, h),
			thumb)
	var can_open := body != null and body.has_open_row_in_view()
	var strip_more: bool = compact(screen) and screen.strip.overflows()
	var hint := WikiChrome.footer_hint(screen.touch, can_open, can_scroll, strip_more)
	var foot_y: float = footer_baseline(vp)
	if hint != "":
		view.label(Vector2(br.position.x, foot_y), hint, 10, false, WikiChrome.DIM)
	if LeagueLedger.bound():
		var today := str(WikiModel.repo().meta().get("current_date", ""))
		if today == "":
			return
		var today_label := FixtureCalendar.day_label(today)
		view.text_right(br.end.x, foot_y, "SAVE  ·  %s" % today_label, 10, false,
			Color(0.96, 0.78, 0.30, 0.55))
		screen.hints.add(DateHints.strip_right(screen.f_med, today_label, br.end.x,
			foot_y, 10), today)
		return
	var snap := str(WikiModel.repo().meta().get("snapshot_date", ""))
	var label := FixtureCalendar.day_label(snap)
	view.text_right(br.end.x, foot_y, "DATA  ·  %s" % label, 10, false,
		Color(0.96, 0.78, 0.30, 0.55))
	if snap != "":
		screen.hints.add(DateHints.strip_right(screen.f_med, label, br.end.x, foot_y, 10), snap)
