class_name ChromeRhythm
extends RefCounted

const CLEAR := 8.0
const ROW_PAD := 4.0
const INSET_X := 8.0
const INSET_Y := 4.0
const SCROLL_END_PAD := 24.0
const BOTTOM_BAND_H := 56.0

const PLAY := "›"
const PENDING := "…"
const ELLIPSIS := "…"
const ROW_LEAD := 6.0
const OPEN_PAD := 16.0


static func ascent(font: Font, size: Variant, surface: StringName = &"chrome") -> float:
	var px := UiTypography.resolve(size, surface)
	if font == null:
		return float(px)
	return font.get_ascent(px)


static func descent(font: Font, size: Variant, surface: StringName = &"chrome") -> float:
	var px := UiTypography.resolve(size, surface)
	if font == null:
		return float(px) * 0.2
	return font.get_descent(px)


static func box_h(font: Font, size: Variant, surface: StringName = &"chrome") -> float:
	return ascent(font, size, surface) + descent(font, size, surface)


static func top(font: Font, size: Variant, baseline_y: float,
		surface: StringName = &"chrome") -> float:
	return baseline_y - ascent(font, size, surface)


static func bottom(font: Font, size: Variant, baseline_y: float,
		surface: StringName = &"chrome") -> float:
	return baseline_y + descent(font, size, surface)


static func clear(font: Font, top_size: Variant, bottom_size: Variant,
		surface: StringName = &"chrome") -> float:
	return descent(font, top_size, surface) + ascent(font, bottom_size, surface)


static func bottom_band_rect(vp: Vector2, safe_bottom: float = 0.0) -> Rect2:
	return Rect2(0.0, maxf(vp.y - safe_bottom - BOTTOM_BAND_H, 0.0), vp.x, BOTTOM_BAND_H)


static func usable_bottom(vp: Vector2, safe_bottom: float = 0.0) -> float:
	return bottom_band_rect(vp, safe_bottom).position.y


static func band_reserve(vp: Vector2) -> float:
	return DisplayCaps.safe_bottom(vp) + BOTTOM_BAND_H


static func scroll_extent(raw: float, view: float, reserve: float = 0.0) -> float:
	var usable_view := maxf(view - maxf(reserve, 0.0), 0.0)
	if raw > usable_view:
		return raw + maxf(reserve, 0.0) + SCROLL_END_PAD
	return raw


static func stack_y(top_baseline: float, font: Font, top_size: Variant,
		bottom_size: Variant, air: float = CLEAR, surface: StringName = &"chrome") -> float:
	return top_baseline + descent(font, top_size, surface) + maxf(air, 0.0) \
		+ ascent(font, bottom_size, surface)


static func pitch(design_h: float, font: Font, size: Variant, pad: float = ROW_PAD,
		surface: StringName = &"chrome") -> float:
	return maxf(design_h, box_h(font, size, surface) + pad)


static func row_baseline(row_h: float, font: Font, size: Variant,
		surface: StringName = &"chrome") -> float:
	var asc := ascent(font, size, surface)
	var desc := descent(font, size, surface)
	var centered := row_h * 0.5 + (asc - desc) * 0.5
	var low := asc + INSET_Y
	var high := row_h - desc - INSET_Y
	if high < low:
		return centered
	return clampf(centered, low, high)


static func stack_baselines(row_h: float, inset: float, font: Font, top_size: Variant,
		bottom_size: Variant, air: float = CLEAR,
		surface: StringName = &"chrome") -> Array:
	var span := box_h(font, top_size, surface) + maxf(air, 0.0) \
		+ box_h(font, bottom_size, surface)
	var top := maxf((row_h - span) * 0.5, inset)
	var first := top + ascent(font, top_size, surface)
	return [first, top + box_h(font, top_size, surface) + maxf(air, 0.0)
		+ ascent(font, bottom_size, surface)]


static func stack_pitch(design_h: float, inset: float, font: Font, top_size: Variant,
		bottom_size: Variant, air: float = CLEAR,
		surface: StringName = &"chrome") -> float:
	var span := box_h(font, top_size, surface) + maxf(air, 0.0) \
		+ box_h(font, bottom_size, surface)
	return maxf(design_h, span + inset * 2.0)


static func inset(rect: Rect2) -> Rect2:
	return Rect2(rect.position + Vector2(INSET_X, INSET_Y),
		Vector2(maxf(rect.size.x - INSET_X * 2.0, 0.0),
			maxf(rect.size.y - INSET_Y * 2.0, 0.0)))


static func room(rect: Rect2) -> Vector2:
	return inset(rect).size


static func width(font: Font, text: String, size: Variant,
		surface: StringName = &"chrome") -> float:
	if font == null:
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.resolve(size, surface)).x


static func holds(text: String, font: Font, size: Variant, room_w: float,
		surface: StringName = &"chrome") -> bool:
	return width(font, text, size, surface) <= room_w + 0.01


static func inscribed(text: String, font: Font, size: Variant, rect: Rect2,
		surface: StringName = &"chrome") -> bool:
	return holds(text, font, size, room(rect).x, surface)


static func plate_w(text: String, font: Font, size: Variant, floor_w: float = 0.0,
		surface: StringName = &"chrome") -> float:
	return maxf(width(font, text, size, surface) + INSET_X * 2.0, floor_w)


static func fit(text: String, font: Font, size: Variant, room_w: float,
		surface: StringName = &"chrome") -> String:
	if font == null or room_w <= 0.0:
		return ""
	if holds(text, font, size, room_w, surface):
		return text
	if not holds(ELLIPSIS, font, size, room_w, surface):
		return ""
	var cut := text
	while cut.length() > 1:
		cut = cut.substr(0, cut.length() - 1).strip_edges()
		var probe := cut + ELLIPSIS
		if holds(probe, font, size, room_w, surface):
			return probe
	return ELLIPSIS


static func chip(text: String, font: Font, size: Variant, rect: Rect2, mark: String = "",
		surface: StringName = &"chrome") -> String:
	var room_w := room(rect).x
	var label := text if mark == "" else "%s %s" % [mark, text]
	if holds(label, font, size, room_w, surface):
		return label
	if mark != "" and holds(text, font, size, room_w, surface):
		return text
	return fit(text, font, size, room_w, surface)


static func mark(kind: String) -> String:
	if kind == "play":
		return PLAY
	if kind == "pending":
		return PENDING
	return ""


static func legible(font: Font, text: String) -> bool:
	if font == null:
		return true
	for i in range(text.length()):
		var ch := text.unicode_at(i)
		if ch < 32:
			continue
		if not font.has_char(ch):
			return false
	return true
