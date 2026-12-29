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
const TOP_MIN := 44.0
const BAND_CLEAR := 8.0
const TITLE_SWATCH_BOTTOM := 4.0
const HEAD_BOTTOM_PAD := 14.0
const CRUMB_BAND_H := 24.0
const CRUMB_TITLE_SIZE := 10
const CRUMB_TITLE_MIN := 40.0
const SNAP_GAP := 8.0


static func _backdrop() -> Color:
	return Color(0.012, 0.020, 0.026, 0.985)


static func _edge() -> Color:
	return Color(0, 0, 0, 0.5)


static func crumbs_present(screen: Object) -> bool:
	if screen == null or not screen.has_method("crumb_pages"):
		return false
	var trail: Array = screen.crumb_pages()
	return not trail.is_empty()


static func metrics(vp: Vector2, compact: bool, touch: bool, has_strip: bool,
		has_crumbs := false) -> Dictionary:
	var width: float = ResponsiveGrid.usable_width(vp)
	if not compact:
		var bold_font: Font = UiTheme.bold()
		var med_font: Font = UiTheme.medium()
		var door_h: float = UiChrome.TAP_H if touch else DESKTOP_DOOR_H
		var top_end: float = maxf(DOOR_Y + door_h, TOP_MIN)
		var eyebrow_top: float = top_end + BAND_CLEAR
		var eyebrow_y: float = eyebrow_top + ChromeRhythm.ascent(bold_font, 10)
		var eyebrow_bottom: float = eyebrow_y + ChromeRhythm.descent(bold_font, 10)
		var title_top: float = eyebrow_bottom + BAND_CLEAR
		var title_y: float = title_top + ChromeRhythm.ascent(bold_font, 34)
		var title_bottom: float = maxf(title_y + ChromeRhythm.descent(bold_font, 34),
			title_y + TITLE_SWATCH_BOTTOM)
		var sub_top: float = title_bottom + BAND_CLEAR
		var sub_y: float = sub_top + ChromeRhythm.ascent(med_font, 10)
		var sub_bottom: float = sub_y + ChromeRhythm.descent(med_font, 10)
		var crumb_top: float = sub_bottom + BAND_CLEAR
		var crumb_h: float = WikiHeaderCrumbs.pill_height(CRUMB_BAND_H, touch)
		var content_bottom: float = crumb_top + crumb_h if has_crumbs else sub_bottom
		return {
			"compact": false, "head": maxf(HEADER, ceilf(content_bottom + HEAD_BOTTOM_PAD)),
			"width": width, "door_y": DOOR_Y, "door_h": door_h, "top_end": top_end,
			"eyebrow_top": eyebrow_top, "eyebrow_y": eyebrow_y, "eyebrow_bottom": eyebrow_bottom,
			"title_y": title_y, "title_top": title_top, "title_bottom": title_bottom,
			"sub_top": sub_top, "sub_y": sub_y, "sub_bottom": sub_bottom,
			"crumb_top": crumb_top, "crumb_h": crumb_h, "content_bottom": content_bottom,
			"title": true, "strip_y": 0.0,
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


static func body_rect(vp: Vector2, compact: bool, touch := false, has_strip := false,
		nav_h := 0.0, bar_shown := true, has_crumbs := false) -> Rect2:
	var m := metrics(vp, compact, touch, has_strip, has_crumbs)
	var w: float = m["width"]
	var head: float = float(m["head"]) + nav_h
	var safe: float = DisplayCaps.safe_bottom(vp)
	var floor_y: float = StatusBarLayout.content_bottom(vp, safe, UiTheme.medium(), bar_shown)
	if not bar_shown:
		floor_y = ChromeRhythm.usable_bottom(vp, safe)
	return Rect2((vp.x - w) * 0.5, head, w, maxf(floor_y - head, 40.0))


static func compact(screen: WikiScreen) -> bool:
	return HudLayout.is_compact(screen.design_vp())


static func body_for(screen: WikiScreen) -> Rect2:
	var bar_shown: bool = screen.status_bar == null or screen.status_bar.shown()
	return body_rect(screen.design_vp(), compact(screen), screen.touch,
		not screen.strip.chips.is_empty(), WikiNavBand.height(screen), bar_shown,
		crumbs_present(screen))


static func page_column(vp: Vector2) -> Rect2:
	return Rect2(ResponsiveGrid.MARGIN, 0.0, ResponsiveGrid.usable_width(vp), vp.y)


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
	var m := metrics(vp, is_phone, screen.touch, not chips.is_empty(), not trail.is_empty())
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
			followed, screen.mouse, strip.cue_left(), strip.cue_right())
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
		var column_right: float = vp.x - ResponsiveGrid.MARGIN
		_title_block(screen, view, 24.0, column_right, m, palette)
		if not trail.is_empty():
			_crumbs(screen, view, trail, column_right, float(m["crumb_top"]),
				float(m["crumb_h"]))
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
	_add_bar_hint(screen)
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


static func _title_block(screen: WikiScreen, view: WikiChromeView, x: float, right_x: float,
		m: Dictionary, palette: Dictionary) -> void:
	var title_y: float = m["title_y"]
	var themed := bool(palette.get("themed", false))
	var ink: Color = palette.get("ink", UiTokens.C_GOLD)
	view.label(Vector2(x, float(m["eyebrow_y"])),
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
	_subtitle(screen, view, x + lead + title_offset, right_x, float(m["sub_y"]))


static func _subtitle(screen: WikiScreen, view: WikiChromeView, sub_x: float, right_x: float,
		y: float) -> void:
	var sub := str(screen.page_data.get("subtitle", ""))
	var snap := str(screen.page_data.get("snapshot", ""))
	var date_label := ""
	if snap != "" and not LeagueLedger.bound():
		date_label = FixtureCalendar.day_label(snap)
	var date_w: float = DateHints.width(screen.f_med, date_label, 10) if date_label != "" else 0.0
	var reserve: float = date_w + SNAP_GAP if date_label != "" else 0.0
	var room: float = maxf(right_x - sub_x - reserve, 0.0)
	var fitted: String = ChromeRhythm.fit(sub, screen.f_med, 10, room)
	view.label(Vector2(sub_x, y), fitted, 10, false, WikiChrome.DIM)
	if date_label == "" or fitted == "" and sub != "":
		return
	var gap: float = SNAP_GAP if fitted != "" else 0.0
	var text_w: float = ChromeRhythm.width(screen.f_med, fitted, 10)
	var at := Vector2(sub_x + text_w + gap, y)
	var shown: String = ChromeRhythm.fit(date_label, screen.f_med, 10, maxf(right_x - at.x, 0.0))
	if shown == "":
		return
	view.label(at, shown, 10, false, WikiChrome.DIM)
	screen.hints.add(DateHints.strip(screen.f_med, shown, at, 10), snap)


static func _crumbs(screen: WikiScreen, view: WikiChromeView, trail: Array, right: float,
		top: float, h: float) -> void:
	if trail.is_empty():
		return
	var font: Font = UiTheme.bold()
	var plan: Dictionary = WikiHeaderCrumbs.plan(trail, font,
		maxf(right - ResponsiveGrid.MARGIN, 0.0))
	var sep: float = float(plan["sep"])
	var x: float = ResponsiveGrid.MARGIN
	var label_base: float = top + WikiHeaderCrumbs.row_base(h, WikiHeaderCrumbs.SIZE)
	if bool(plan["cue"]):
		view.label(Vector2(x, label_base), ChromeRhythm.ELLIPSIS, WikiHeaderCrumbs.SIZE, true,
			WikiChrome.DIM)
		x += ChromeRhythm.width(font, ChromeRhythm.ELLIPSIS, WikiHeaderCrumbs.SIZE) \
			+ WikiHeaderCrumbs.GAP
		view.label(Vector2(x, label_base), ChromeRhythm.PLAY, WikiHeaderCrumbs.SIZE, true,
			WikiChrome.DIM)
		x += ChromeRhythm.width(font, ChromeRhythm.PLAY, WikiHeaderCrumbs.SIZE) \
			+ WikiHeaderCrumbs.GAP
	var pills: Array = plan["pills"]
	for j in range(pills.size()):
		if j > 0:
			view.label(Vector2(x + WikiHeaderCrumbs.GAP, label_base), ChromeRhythm.PLAY,
				WikiHeaderCrumbs.SIZE, true, WikiChrome.DIM)
			x += sep
		var item: Dictionary = pills[j]
		var w: float = float(item["width"])
		var r := Rect2(x, top, w, h)
		var hovered := r.has_point(screen.mouse)
		view.panel(r, WikiChrome.PANEL_LIGHT if hovered else WikiChrome.PANEL, 6,
			Color(1, 1, 1, 0.12 if hovered else 0.06), 1)
		view.label(Vector2(x + 11.0, label_base), str(item["label"]), WikiHeaderCrumbs.SIZE,
			true, WikiChrome.TEXT if hovered else WikiChrome.DIM)
		_door(screen, "crumb:%d" % int(item["index"]), r)
		x += w
	var has_pills: bool = not pills.is_empty()
	var title_room: float = right - x - (sep if has_pills else 0.0)
	if title_room < CRUMB_TITLE_MIN:
		return
	if has_pills:
		view.label(Vector2(x + WikiHeaderCrumbs.GAP, label_base), ChromeRhythm.PLAY,
			WikiHeaderCrumbs.SIZE, true, WikiChrome.DIM)
		x += sep
	var title := str(screen.page_data.get("title", ""))
	var fitted: String = ChromeRhythm.fit(title, font, CRUMB_TITLE_SIZE, title_room)
	var title_base: float = top + WikiHeaderCrumbs.row_base(h, CRUMB_TITLE_SIZE)
	view.label(Vector2(x, title_base), fitted, CRUMB_TITLE_SIZE, true, WikiChrome.GOLD)


static func _add_bar_hint(screen: WikiScreen) -> void:
	if screen.status_bar == null:
		return
	var zone: Dictionary = screen.status_bar.date_zone()
	if zone.is_empty():
		return
	screen.hints.add(zone["rect"] as Rect2, str(zone["date"]))


static func _furniture(screen: WikiScreen, view: WikiChromeView, _vp: Vector2, br: Rect2,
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
