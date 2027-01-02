class_name HudLayout
extends RefCounted


const PANEL_MARGIN := 24.0

const DESIGN_H := 900.0
const COMPACT_H := 620.0


const HUD_SLIDE_SECONDS := 0.22
const HUD_SLIDE_TOP := 168.0
const HUD_SLIDE_BOTTOM := 148.0
const HUD_TOGGLE_W := 132.0
const HUD_TOGGLE_H := 30.0
const HUD_TOGGLE_TAP := 44.0
const CAMERA_PILL_W := 108.0
const CAMERA_PILL_H := 30.0
const CAMERA_PILL_TAP := 44.0


static func is_compact(vp: Vector2) -> bool:
	return vp.y < COMPACT_H


static func px(role: StringName) -> float:
	return float(UiTypography.hud_size(role))


static func line_h(role: StringName) -> float:
	return ChromeRhythm.box_h(UiTypography.font(role), role, &"hud")


static func descent(role: StringName) -> float:
	return ChromeRhythm.descent(UiTypography.font(role), role, &"hud")


static func scale_for(dp_height: float) -> float:
	return clampf(DESIGN_H / maxf(dp_height, 1.0), 1.0, 2.6)


static func overlay_scale() -> float:
	if not DisplayCaps.touch():
		return 1.0
	var px := DisplayCaps.screen_size()
	var density: float = maxf(DisplayCaps.screen_scale(), DisplayCaps.screen_dpi() / 160.0)
	if px.x <= 0 or px.y <= 0 or density <= 0.0:
		return 1.0
	return scale_for(float(mini(px.x, px.y)) / density)


static func _commentary_h(compact: bool) -> float:
	var gap := 2.0
	var text: float = line_h(&"lead") + gap + line_h(&"body")
	var bottom_pad := 1.0 if compact else 13.0
	return maxf(40.0 if compact else 52.0, ceilf(3.0 + text + bottom_pad))


static func _commentary_top(vp: Vector2) -> float:
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var bar: Rect2 = HudControlsPage.rect(vp, is_compact(vp))
	var compact: bool = is_compact(vp)
	var gap: float = 4.0 if compact else 8.0
	var h: float = _commentary_h(compact)
	return minf(bar.position.y - gap - h, floor_y - 8.0 - h)


static func commentary_rect(vp: Vector2) -> Rect2:
	var compact: bool = is_compact(vp)
	var h: float = _commentary_h(compact)
	var top := _commentary_top(vp)
	var w: float = minf(620.0, vp.x - 2.0 * PANEL_MARGIN)
	if _camera_pill_fallback(vp, compact):
		var pill_x: float = vp.x - PANEL_MARGIN - CAMERA_PILL_W
		w = minf(w, pill_x - 8.0 - PANEL_MARGIN)
	return Rect2(PANEL_MARGIN, top, maxf(w, 0.0), h)


static func _hud_toggle_y(vp: Vector2, touch: bool) -> float:
	var h: float = HUD_TOGGLE_TAP if (touch or is_compact(vp)) else HUD_TOGGLE_H
	var top: float = _commentary_top(vp) - 8.0 - h
	return maxf(top, scoreboard_rect(vp).end.y + 4.0)


static func _camera_pill_fallback(vp: Vector2, touch := false) -> bool:
	var h: float = CAMERA_PILL_TAP if (touch or is_compact(vp)) else CAMERA_PILL_H
	var r := Rect2(vp.x - PANEL_MARGIN - CAMERA_PILL_W, _hud_toggle_y(vp, touch),
		CAMERA_PILL_W, h)
	return r.intersects(HudStatsPage.rect(vp))


static func camera_pill_rect(vp: Vector2, touch := false) -> Rect2:
	var h: float = CAMERA_PILL_TAP if (touch or is_compact(vp)) else CAMERA_PILL_H
	var y: float = _hud_toggle_y(vp, touch)
	if _camera_pill_fallback(vp, touch):
		y = HudStatsPage.rect(vp).end.y + 4.0
	return Rect2(vp.x - PANEL_MARGIN - CAMERA_PILL_W, y, CAMERA_PILL_W, h)


static func sim_chip_rect(vp: Vector2, touch := false) -> Rect2:
	var band := pitch_band(vp, touch)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var y: float = band.position.y + 6.0 if is_compact(vp) else floor_y - 156.0
	var w := 226.0
	var h: float = maxf(26.0, px(&"label") + 6.0)
	var r := Rect2(vp.x * 0.5 - w * 0.5, y, w, h)
	var pill := camera_pill_rect(vp, touch)
	var toggle := hud_toggle_rect(vp, touch)
	if r.intersects(pill):
		r.position.y = pill.position.y - 8.0 - r.size.y
	elif r.intersects(toggle):
		r.position.y = toggle.position.y - 8.0 - r.size.y
	return r


static func hud_toggle_rect(vp: Vector2, touch := false) -> Rect2:
	var h: float = HUD_TOGGLE_TAP if (touch or is_compact(vp)) else HUD_TOGGLE_H
	return Rect2(PANEL_MARGIN, _hud_toggle_y(vp, touch), HUD_TOGGLE_W, h)


static func scoreboard_stack() -> Dictionary:
	var clock: float = line_h(&"subhead")
	var score: float = line_h(&"hero")
	var half: float = line_h(&"caption")
	return {"clock": clock, "score": score, "half": half}


static func scoreboard_height() -> float:
	var parts := scoreboard_stack()
	var body: float = float(parts["clock"]) + float(parts["score"]) + float(parts["half"]) + 2.0
	return maxf(86.0, ceilf(body) + 4.0)


static func scoreboard_rect(vp: Vector2) -> Rect2:
	var h: float = scoreboard_height()
	if is_compact(vp):
		var w: float = maxf(vp.x - (2.0 * PANEL_MARGIN + HudStatsPage.COMPACT_W + 10.0), 320.0)
		return Rect2(PANEL_MARGIN, 12.0, w, h)
	return Rect2(vp.x * 0.5 - 320.0, 14.0, 640.0, h)


static func pitch_band(vp: Vector2, touch := false) -> Rect2:
	var top: float = scoreboard_rect(vp).end.y + 27.0
	var bottom: float = HudControlsPage.rect(vp, touch).position.y
	return Rect2(PANEL_MARGIN, top, vp.x - 2.0 * PANEL_MARGIN, maxf(bottom - top, 0.0))


static func pitch_fit(vp_logical: Vector2, scale: float, touch := false) -> Dictionary:
	var fit := minf(vp_logical.y / 102.0, (vp_logical.x - 40.0) / 135.0)
	var band := pitch_band(vp_logical / maxf(scale, 0.001), touch)
	var band_fit: float = (band.size.y + ChromeRhythm.BOTTOM_BAND_H) * scale / 76.0
	var offset := 0.0
	if band_fit < fit:
		fit = band_fit
		var band_mid: float = (band.position.y + band.size.y * 0.5) * scale
		offset = (band_mid - vp_logical.y * 0.5) / maxf(fit, 0.001)
	return {"zoom": maxf(fit, 3.0), "offset": offset}
