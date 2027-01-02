class_name StatusBarLayout
extends RefCounted


const TEXT_SIZE := &"caption"
const CLEAR := ChromeRhythm.CLEAR
const BAR_H := 24.0
const TEXT_PAD := 8.0
const SAFE_X := 24.0
const DATE_PAD := 8.0
const TIP_GAP := 24.0
const TIP_MIN := 96.0
const NAME_MIN := 48.0
const SEP := " · "
const SNAPSHOT := "SNAPSHOT"


static func font_size() -> int:
	return UiTypography.size(StringName(TEXT_SIZE))


static func text_h(font: Font) -> float:
	return ChromeRhythm.box_h(font, TEXT_SIZE)


static func text_width(font: Font, text: String) -> float:
	return ChromeRhythm.width(font, text, TEXT_SIZE)


static func height(font: Font) -> float:
	return maxf(BAR_H, text_h(font) + TEXT_PAD)


static func hides_for_size(vp: Vector2, header_shows: bool) -> bool:
	return vp.x > vp.y and vp.y < HudLayout.COMPACT_H and header_shows


static func shows(vp: Vector2, header_shows: bool, has_context: bool, has_tip: bool) -> bool:
	if not has_context and not has_tip:
		return false
	return not hides_for_size(vp, header_shows)


static func bar_rect(vp: Vector2, safe_bottom: float, font: Font) -> Rect2:
	var h := height(font)
	return Rect2(0.0, ChromeRhythm.usable_bottom(vp, safe_bottom) - h, vp.x, h)


static func content_bottom(vp: Vector2, safe_bottom: float, font: Font, shown: bool) -> float:
	if not shown:
		return ChromeRhythm.usable_bottom(vp, safe_bottom)
	return bar_rect(vp, safe_bottom, font).position.y - ChromeRhythm.CLEAR


static func body_bottom(vp: Vector2, safe_bottom: float, font: Font, shown: bool,
		row_h: float = 0.0) -> float:
	var floor_y := content_bottom(vp, safe_bottom, font, shown)
	if row_h <= 0.0:
		return floor_y
	return floor_y - row_h - ChromeRhythm.CLEAR


static func bounds(vp: Vector2, margins: Vector4, column: Rect2 = Rect2()) -> Vector2:
	if column.size.x > 0.0:
		return Vector2(column.position.x, column.end.x)
	var left := margins.x + SAFE_X
	var right := vp.x - margins.z - SAFE_X
	return Vector2(left, maxf(right, left))


static func parts(save_open: bool, save_name: String, season_label: String,
		date: String) -> PackedStringArray:
	var day := FixtureCalendar.day_label(date)
	var out := PackedStringArray()
	if save_open:
		var name := save_name.strip_edges()
		var season := season_label.strip_edges()
		if name != "":
			out.append(name)
		if season != "":
			out.append(season)
		if day != "":
			out.append(day)
	elif day != "":
		out.append(SNAPSHOT)
		out.append(day)
	return out


static func context(save_open: bool, save_name: String, season_label: String, date: String) -> String:
	return SEP.join(parts(save_open, save_name, season_label, date))


static func fit_context(font: Font, save_open: bool, save_name: String, season_label: String,
		date: String, room_w: float) -> String:
	var full := context(save_open, save_name, season_label, date)
	if full == "" or ChromeRhythm.holds(full, font, TEXT_SIZE, room_w):
		return full
	var day := FixtureCalendar.day_label(date)
	if day == "":
		return full
	if not save_open:
		return day
	var name := save_name.strip_edges()
	var season := season_label.strip_edges()
	var rest := day if season == "" else season + SEP + day
	if name != "":
		var sep_w: float = ChromeRhythm.width(font, SEP, TEXT_SIZE) if rest != "" else 0.0
		var room: float = room_w - sep_w - ChromeRhythm.width(font, rest, TEXT_SIZE)
		var short := _short_name(font, name, room)
		if short != "":
			return short + (SEP if rest != "" else "") + rest
	if season != "":
		var sep_w2: float = ChromeRhythm.width(font, SEP, TEXT_SIZE)
		var room2: float = room_w - sep_w2 - ChromeRhythm.width(font, day, TEXT_SIZE)
		var short2 := _short_name(font, name, room2)
		if short2 != "":
			return short2 + SEP + day
	return day


static func _short_name(font: Font, name: String, room_w: float) -> String:
	if name == "" or room_w < NAME_MIN:
		return ""
	if ChromeRhythm.holds(name, font, TEXT_SIZE, room_w):
		return name
	var cut := ChromeRhythm.fit(name, font, TEXT_SIZE, room_w)
	if cut == "" or cut == ChromeRhythm.ELLIPSIS:
		return ""
	return cut


static func fit_tip(font: Font, tip_full: String, tip_short: String, room_w: float) -> String:
	if room_w <= 0.0:
		return ""
	if tip_full != "" and ChromeRhythm.holds(tip_full, font, TEXT_SIZE, room_w):
		return tip_full
	if tip_short != "" and ChromeRhythm.holds(tip_short, font, TEXT_SIZE, room_w):
		return tip_short
	if room_w < TIP_MIN:
		return ""
	var base := tip_full if tip_full != "" else tip_short
	if base == "":
		return ""
	var cut := ChromeRhythm.fit(base, font, TEXT_SIZE, room_w)
	if cut == "" or cut == ChromeRhythm.ELLIPSIS:
		return ""
	return cut


static func layout(font: Font, vp: Vector2, margins: Vector4, header_shows: bool,
		save_open: bool, save_name: String, season_label: String, date: String,
		tip_full: String, tip_short: String, column: Rect2 = Rect2()) -> Dictionary:
	var span := bounds(vp, margins, column)
	var avail := maxf(span.y - span.x, 0.0)
	var ctx := fit_context(font, save_open, save_name, season_label, date, avail)
	var ctx_w: float = ChromeRhythm.width(font, ctx, TEXT_SIZE)
	var room := avail - ctx_w - TIP_GAP
	var tip := fit_tip(font, tip_full, tip_short, room)
	var shown := shows(vp, header_shows, ctx != "", tip != "")
	var bottom := ChromeRhythm.usable_bottom(vp, margins.w)
	var rect := Rect2()
	var zone := Rect2()
	var day := FixtureCalendar.day_label(date)
	if shown:
		rect = bar_rect(vp, margins.w, font)
		bottom = rect.position.y - ChromeRhythm.CLEAR
		if day != "":
			var date_w: float = ChromeRhythm.width(font, day, TEXT_SIZE)
			var date_right: float = span.x + ctx_w
			zone = Rect2(date_right - date_w - DATE_PAD, rect.position.y,
				date_w + DATE_PAD * 2.0, rect.size.y)
	return {
		"shown": shown,
		"rect": rect,
		"context": ctx if shown else "",
		"tip": tip if shown else "",
		"bounds": span,
		"content_bottom": bottom,
		"date_rect": zone,
		"date": date if shown else "",
	}
