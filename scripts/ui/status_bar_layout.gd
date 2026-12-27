class_name StatusBarLayout
extends RefCounted


const SIZE := 10
const BAR_H := 24.0
const PAD := 8.0
const SIDE := 24.0
const GAP := 24.0
const TIP_MIN := 96.0
const NAME_MIN := 48.0
const DATE_PAD := 8.0
const SEP := " · "
const SNAPSHOT := "SNAPSHOT"


static func height(font: Font) -> float:
	return maxf(BAR_H, ChromeRhythm.box_h(font, SIZE) + PAD)


static func bar_rect(vp: Vector2, font: Font, safe_bottom: float = 0.0) -> Rect2:
	var h := height(font)
	return Rect2(0.0, ChromeRhythm.usable_bottom(vp, safe_bottom) - h, vp.x, h)


static func button_bottom(vp: Vector2, font: Font, safe_bottom: float = 0.0,
		shown: bool = true) -> float:
	if shown:
		return bar_rect(vp, font, safe_bottom).position.y - ChromeRhythm.CLEAR
	return ChromeRhythm.usable_bottom(vp, safe_bottom)


static func content_bottom(vp: Vector2, font: Font, safe_bottom: float = 0.0,
		button_h: float = 0.0, shown: bool = true) -> float:
	var bottom := button_bottom(vp, font, safe_bottom, shown)
	if button_h > 0.0:
		return bottom - ChromeRhythm.CLEAR - button_h
	return bottom


static func context_parts(values: Dictionary) -> Array:
	if bool(values.get("save_open", false)):
		var parts: Array = []
		var name := str(values.get("save_name", "")).strip_edges()
		var season := str(values.get("season", "")).strip_edges()
		var day := FixtureCalendar.day_label(str(values.get("date", "")))
		if name != "":
			parts.append(name)
		if season != "":
			parts.append(season)
		if day != "":
			parts.append(day)
		return parts
	var snap_day := FixtureCalendar.day_label(str(values.get("snapshot_date", "")))
	if snap_day == "":
		return []
	return [SNAPSHOT, snap_day]


static func context_text(values: Dictionary) -> String:
	return _join(context_parts(values))


static func is_shown(vp: Vector2, values: Dictionary, header_has_context: bool) -> bool:
	var has_context := context_text(values) != ""
	var has_tip := str(values.get("tip_full", "")).strip_edges() != "" \
		or str(values.get("tip_short", "")).strip_edges() != ""
	if not has_context and not has_tip:
		return false
	if header_has_context and vp.x > vp.y and vp.y < HudLayout.COMPACT_H:
		return false
	return true


static func fit_context(values: Dictionary, font: Font, room: float) -> String:
	var full := context_text(values)
	if full == "" or ChromeRhythm.width(font, full, SIZE) <= room + 0.01:
		return full
	if not bool(values.get("save_open", false)):
		return FixtureCalendar.day_label(str(values.get("snapshot_date", "")))
	return _fit_save_context(values, font, room)


static func fit_tip(full: String, short: String, room: float, font: Font) -> String:
	var wide_tip := full.strip_edges()
	var narrow_tip := short.strip_edges()
	if wide_tip != "" and ChromeRhythm.width(font, wide_tip, SIZE) <= room + 0.01:
		return wide_tip
	if narrow_tip != "" and ChromeRhythm.width(font, narrow_tip, SIZE) <= room + 0.01:
		return narrow_tip
	if room < TIP_MIN - 0.01:
		return ""
	var base := narrow_tip if narrow_tip != "" else wide_tip
	if base == "":
		return ""
	return ChromeRhythm.fit(base, font, SIZE, room)


static func text_span(vp: Vector2, margins: Vector4, column: Rect2 = Rect2()) -> Vector2:
	var safe_left := clampf(margins.x, 0.0, maxf(vp.x, 0.0))
	var safe_right := clampf(vp.x - margins.z, safe_left, maxf(vp.x, 0.0))
	if column.size.x > 0.0:
		var left := clampf(column.position.x, safe_left, safe_right)
		var right := clampf(column.end.x, left, safe_right)
		return Vector2(left, right)
	var left := safe_left + SIDE
	var right := safe_right - SIDE
	if right < left:
		left = (safe_left + safe_right) * 0.5
		right = left
	return Vector2(left, right)


static func layout(values: Dictionary, vp: Vector2, font: Font,
		margins: Vector4 = Vector4.ZERO, column: Rect2 = Rect2(),
		header_has_context: bool = false) -> Dictionary:
	var bar := bar_rect(vp, font, margins.w)
	if not is_shown(vp, values, header_has_context):
		return {
			"visible": false, "bar": Rect2(), "context": "", "tip": "",
			"context_rect": Rect2(), "tip_rect": Rect2(), "date": "",
			"date_rect": Rect2(), "baseline": 0.0,
		}
	var span := text_span(vp, margins, column)
	var avail := maxf(span.y - span.x, 0.0)
	var context := fit_context(values, font, avail)
	var context_w := ChromeRhythm.width(font, context, SIZE) if context != "" else 0.0
	var tip_room := avail if context == "" else maxf(avail - context_w - GAP, 0.0)
	var tip := fit_tip(str(values.get("tip_full", "")), str(values.get("tip_short", "")),
		tip_room, font)
	var tip_w := ChromeRhythm.width(font, tip, SIZE) if tip != "" else 0.0
	var context_rect := Rect2(span.x, bar.position.y, context_w, bar.size.y)
	var tip_rect := Rect2(span.y - tip_w, bar.position.y, tip_w, bar.size.y) if tip != "" \
		else Rect2()
	var code := _date_code(values)
	var day := FixtureCalendar.day_label(code) if code != "" else ""
	var date_rect := Rect2()
	if day != "" and context.ends_with(day):
		var day_w := ChromeRhythm.width(font, day, SIZE)
		date_rect = Rect2(span.x + context_w - day_w - DATE_PAD, bar.position.y,
			day_w + DATE_PAD * 2.0, bar.size.y)
	var baseline := bar.position.y + (bar.size.y - ChromeRhythm.box_h(font, SIZE)) * 0.5 \
		+ ChromeRhythm.ascent(font, SIZE)
	return {
		"visible": true, "bar": bar, "context": context, "tip": tip,
		"context_rect": context_rect, "tip_rect": tip_rect,
		"date": code if date_rect.size.x > 0.0 else "",
		"date_rect": date_rect, "baseline": baseline,
	}


static func _fit_save_context(values: Dictionary, font: Font, room: float) -> String:
	var name := str(values.get("save_name", "")).strip_edges()
	var season := str(values.get("season", "")).strip_edges()
	var day := FixtureCalendar.day_label(str(values.get("date", "")))
	if day == "":
		if name == "":
			if season == "":
				return ""
			return ChromeRhythm.fit(season, font, SIZE, room)
		var named := _join([name, season])
		if named != "" and ChromeRhythm.width(font, named, SIZE) <= room + 0.01:
			return named
		if season != "":
			var name_room := room - ChromeRhythm.width(font, SEP + season, SIZE)
			if name_room >= NAME_MIN:
				var short_name := ChromeRhythm.fit(name, font, SIZE, name_room)
				var candidate := _join([short_name, season])
				if short_name != "" and ChromeRhythm.width(font, candidate, SIZE) <= room + 0.01:
					return candidate
		return ChromeRhythm.fit(name, font, SIZE, room)
	if name == "":
		if season != "":
			var with_season := _join([season, day])
			if ChromeRhythm.width(font, with_season, SIZE) <= room + 0.01:
				return with_season
		return day
	var suffix := _join([season, day])
	if suffix != "":
		var season_room := room - ChromeRhythm.width(font, SEP, SIZE) \
			- ChromeRhythm.width(font, suffix, SIZE)
		if season_room >= NAME_MIN:
			var short_name := ChromeRhythm.fit(name, font, SIZE, season_room)
			var candidate := _join([short_name, season, day])
			if short_name != "" and ChromeRhythm.width(font, candidate, SIZE) <= room + 0.01:
				return candidate
	var name_day := _join([name, day])
	if ChromeRhythm.width(font, name_day, SIZE) <= room + 0.01:
		return name_day
	var date_room := room - ChromeRhythm.width(font, SEP, SIZE) \
		- ChromeRhythm.width(font, day, SIZE)
	if date_room >= NAME_MIN:
		var short_date_name := ChromeRhythm.fit(name, font, SIZE, date_room)
		var candidate := _join([short_date_name, day])
		if short_date_name != "" and ChromeRhythm.width(font, candidate, SIZE) <= room + 0.01:
			return candidate
	return day


static func _date_code(values: Dictionary) -> String:
	var raw := str(values.get("date", "")) if bool(values.get("save_open", false)) \
		else str(values.get("snapshot_date", ""))
	return raw if FixtureCalendar.day_label(raw) != "" else ""


static func _join(parts: Array) -> String:
	var kept: Array = []
	for raw in parts:
		var part := str(raw).strip_edges()
		if part != "":
			kept.append(part)
	return SEP.join(PackedStringArray(kept))
