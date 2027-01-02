class_name WikiHeaderPaint
extends RefCounted


const CLOSE_W := 44.0
const CRUMB_H := 22.0
const CRUMB_TITLE_MIN := 40.0
const SNAP_GAP := 8.0


static func _backdrop() -> Color:
	return Color(0.012, 0.020, 0.026, 0.985)


static func _edge() -> Color:
	return Color(0, 0, 0, 0.5)


static func _door(screen: WikiScreen, id: String, r: Rect2) -> void:
	screen.buttons.append({"id": id, "rect": r})


static func _news_page(kind: String) -> bool:
	return kind == WikiModel.TEAM or kind == WikiModel.PLAYER or kind == WikiModel.LEAGUE \
		or kind == WikiModel.CUP


static func _news_door(screen: WikiScreen, view: WikiChromeView, back_rect: Rect2,
		follow: Dictionary, close_rect: Rect2, is_phone: bool) -> Rect2:
	var page: Dictionary = screen.current()
	if not bool(screen.get("news_available")) or not _news_page(str(page.get("page", ""))):
		return Rect2()
	var news_w: float = 44.0 if (is_phone or screen.touch) else 72.0
	var anchor_x: float = (follow["rect"] as Rect2).position.x if not follow.is_empty() \
		else close_rect.position.x
	var rect := Rect2(anchor_x - news_w - SNAP_GAP, back_rect.position.y, news_w,
		back_rect.size.y)
	if rect.position.x < back_rect.end.x + SNAP_GAP:
		return Rect2()
	view.button(rect, "NEWS", &"label", rect.has_point(screen.mouse), false)
	_door(screen, "news", rect)
	return rect


static func paint(screen: WikiScreen) -> void:
	var vp: Vector2 = screen.design_vp()
	var is_phone: bool = WikiHeader.compact(screen)
	var strip: WikiPageStrip = screen.strip
	var chips: Array = strip.chips
	var trail: Array = screen.crumb_pages()
	var followed: Dictionary = screen.body.followed if screen.body != null else {}
	var full_name := str(screen.page_data.get("full_name", ""))
	var m := WikiHeader.metrics(vp, is_phone, screen.touch, not chips.is_empty(),
		not trail.is_empty(), full_name)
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
	var br := WikiHeader.body_for(screen)
	view.begin()
	view.fill(Rect2(Vector2.ZERO, vp), _backdrop())
	if themed:
		view.fill(Rect2(0, 0, vp.x, 4), bar)
		view.fill(Rect2(0, 4, vp.x, maxf(float(m["head"]) - 10.0, 0.0)), wash)
	else:
		view.fill(Rect2(0, 0, vp.x, 3), _edge())
	view.fill(Rect2(0, vp.y - 3, vp.x, 3), _edge())
	var back_rect := Rect2(24.0, float(m["door_y"]), WikiHeader.DOOR_W, float(m["door_h"]))
	var close_rect := Rect2(vp.x - 68.0, back_rect.position.y, CLOSE_W, back_rect.size.y)
	var band := Rect2()
	if is_phone and not chips.is_empty():
		band = WikiHeader.strip_band(vp, screen.touch)
		view.strip(band.position, strip.rects, chips, strip.short, strip.scroll, band.size.x,
			followed, screen.mouse, strip.cue_left(), strip.cue_right())
		_cover_band(view, vp, band, wash if themed else _backdrop())
	view.button(back_rect, "‹  BACK", &"label", back_rect.has_point(screen.mouse), false)
	_door(screen, "back", back_rect)
	view.button(close_rect, "✕", &"label", close_rect.has_point(screen.mouse), false)
	_door(screen, "close", close_rect)
	var follow := WikiInterest.door(screen.current(), LeagueSeason.active, vp, back_rect,
		close_rect, is_phone)
	if not follow.is_empty():
		WikiInterest.show(view, follow["rect"], str(follow["text"]),
			bool(follow["followed"]), (follow["rect"] as Rect2).has_point(screen.mouse), is_phone)
		_door(screen, str(follow["id"]), follow["rect"])
	var news_rect := _news_door(screen, view, back_rect, follow, close_rect, is_phone)
	var reading_right: float = news_rect.position.x - 12.0 if news_rect.size.x > 0.0 \
		else ((follow["rect"] as Rect2).position.x - 12.0 if not follow.is_empty() \
		else close_rect.position.x - 12.0)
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
		_reading(screen, view, WikiHeader.reading_left(vp, back_rect), reading_right,
			(back_rect.position.y + back_rect.size.y * 0.5) + 4.0, trail, palette)
	var divider := Color(bar, 0.32) if themed else Color(1, 1, 1, 0.07)
	view.line(Vector2(br.position.x, float(m["head"]) - 6.0),
		Vector2(br.position.x + br.size.x, float(m["head"]) - 6.0), divider, 1)
	WikiNavBand.paint(screen, view, vp)
	furniture(screen, view, vp, br, palette)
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
	var crumb_role: StringName = &"label"
	var crumb_px := UiTypography.size(crumb_role)
	for i in range(trail.size()):
		var entry: Dictionary = trail[i]
		var label := WikiModel.label(str(entry["page"]), str(entry["id"]))
		var w: float = maxf(46.0, screen.f_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT,
			-1, crumb_px).x + 22.0)
		if x + w > right:
			return
		var r := Rect2(x, baseline - 16.0, w, CRUMB_H)
		var hovered := r.has_point(screen.mouse)
		view.panel(r, WikiChrome.PANEL_LIGHT if hovered else WikiChrome.PANEL, 6,
			Color(1, 1, 1, 0.12 if hovered else 0.06), 1)
		view.label(Vector2(x + 11.0, baseline - 1.0), label, crumb_role, true,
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
	var title_role: StringName = crumb_role if not trail.is_empty() else &"body"
	var ink: Color = WikiChrome.GOLD if not trail.is_empty() else WikiChrome.TEXT
	view.label(Vector2(title_x, baseline), WikiChrome.fit(screen.f_bold, title, title_role, room),
		title_role, true, ink)


static func _title_block(screen: WikiScreen, view: WikiChromeView, x: float, right_x: float,
		m: Dictionary, palette: Dictionary) -> void:
	var title_y: float = m["title_y"]
	var themed := bool(palette.get("themed", false))
	var ink: Color = palette.get("ink", UiTokens.C_GOLD)
	var title_role: StringName = &"display"
	var title_px := UiTypography.size(title_role)
	view.label(Vector2(x, float(m["eyebrow_y"])),
		str(screen.page_data.get("eyebrow", "")), &"caption", true, ink)
	var tex: Texture2D = screen.page_data.get("flag", null) as Texture2D
	var lead := 0.0
	if tex != null:
		var box: Vector2 = EntityLabel.heading_flag_size(float(title_px))
		var flag_y: float = EntityLabel.heading_flag_y(title_y, screen.f_bold,
			float(title_px), box.y)
		view.flag(Rect2(x, flag_y, box.x, box.y), tex)
		lead = box.x + EntityLabel.heading_flag_gap(float(title_px))
	var cap_top: float = EntityLabel.heading_flag_y(title_y, screen.f_bold,
		float(title_px), screen.f_bold.get_ascent(title_px))
	var cap_h: float = title_y - cap_top
	var title_offset := 12.0
	if themed:
		view.fill(Rect2(x + lead, cap_top, 5.0, cap_h), palette.get("bar", UiTokens.C_GOLD))
		view.fill(Rect2(x + lead + 5.0, cap_top, 5.0, cap_h),
			palette.get("secondary", UiTokens.C_PANEL_LIGHT))
		title_offset = 16.0
	else:
		view.fill(Rect2(x + lead, cap_top, 3, cap_h), ink)
	var title := str(screen.page_data.get("title", ""))
	view.label(Vector2(x + lead + title_offset, title_y), title, title_role, true, WikiChrome.TEXT)
	if str(screen.current().get("page", "")) == WikiModel.TEAM:
		screen.names.add(InterestNames.strip(screen.f_bold, title,
			x + lead + title_offset, title_y, title_px), str(screen.current().get("id", "")))
	elif str(screen.current().get("page", "")) == WikiModel.PLAYER:
		screen.names.add_player(
			InterestNames.strip(screen.f_bold, title, x + lead + title_offset, title_y, title_px),
			str(screen.current().get("id", "")))
	var full := str(screen.page_data.get("full_name", ""))
	var full_h: float = float(m.get("full_h", 0.0))
	if full != "" and full_h > 0.0:
		view.wrapped(Rect2(x + lead + title_offset, float(m["full_top"]),
			maxf(float(m["width"]) - WikiHeader.FULL_LANE_PAD, 80.0), full_h),
			full, WikiHeader.FULL_ROLE, true, UiTheme.color(&"soft"))
	_subtitle(screen, view, x + lead + title_offset, right_x, float(m["sub_y"]))


static func _subtitle(screen: WikiScreen, view: WikiChromeView, sub_x: float, right_x: float,
		y: float) -> void:
	var sub := str(screen.page_data.get("subtitle", ""))
	var snap := str(screen.page_data.get("snapshot", ""))
	var date_label := ""
	if snap != "" and not LeagueLedger.bound():
		date_label = FixtureCalendar.day_label(snap)
	var sub_role: StringName = &"meta"
	var px := UiTypography.size(sub_role)
	var date_w: float = DateHints.width(screen.f_med, date_label, px) if date_label != "" else 0.0
	var reserve: float = date_w + SNAP_GAP if date_label != "" else 0.0
	var room: float = maxf(right_x - sub_x - reserve, 0.0)
	var fitted: String = ChromeRhythm.fit(sub, screen.f_med, sub_role, room)
	view.label(Vector2(sub_x, y), fitted, sub_role, false, WikiChrome.DIM)
	if date_label == "" or fitted == "" and sub != "":
		return
	var gap: float = SNAP_GAP if fitted != "" else 0.0
	var text_w: float = ChromeRhythm.width(screen.f_med, fitted, sub_role)
	var at := Vector2(sub_x + text_w + gap, y)
	var shown: String = ChromeRhythm.fit(date_label, screen.f_med, sub_role, maxf(right_x - at.x, 0.0))
	if shown == "":
		return
	view.label(at, shown, sub_role, false, WikiChrome.DIM)
	screen.hints.add(DateHints.strip(screen.f_med, shown, at, px), snap)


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
	var title_role: StringName = &"caption"
	var title_px := UiTypography.size(title_role)
	var fitted: String = ChromeRhythm.fit(title, font, title_role, title_room)
	var title_base: float = top + WikiHeaderCrumbs.row_base(h, title_role)
	view.label(Vector2(x, title_base), fitted, title_role, true, WikiChrome.GOLD)


static func _add_bar_hint(screen: WikiScreen) -> void:
	if screen.status_bar == null:
		return
	var zone: Dictionary = screen.status_bar.date_zone()
	if zone.is_empty():
		return
	screen.hints.add(zone["rect"] as Rect2, str(zone["date"]))


static func furniture(screen: WikiScreen, view: WikiChromeView, _vp: Vector2, br: Rect2,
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
