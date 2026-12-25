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


static func is_compact(vp: Vector2) -> bool:
	return vp.y < COMPACT_H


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


static func commentary_rect(vp: Vector2) -> Rect2:
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var bar: Rect2 = HudControlsPage.rect(vp, is_compact(vp))
	var compact: bool = is_compact(vp)
	var gap: float = 4.0 if compact else 8.0
	var h: float = 40.0 if compact else 52.0
	var top: float = minf(bar.position.y - gap - h, floor_y - 8.0 - h)
	return Rect2(PANEL_MARGIN, top, minf(620.0, vp.x - 2.0 * PANEL_MARGIN), h)


static func sim_chip_rect(vp: Vector2, touch := false) -> Rect2:
	var band := pitch_band(vp, touch)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var y: float = band.position.y + 6.0 if is_compact(vp) else floor_y - 156.0
	var w := 226.0
	return Rect2(vp.x * 0.5 - w * 0.5, y, w, 26.0)


static func hud_toggle_rect(vp: Vector2, touch := false) -> Rect2:
	var h: float = HUD_TOGGLE_TAP if (touch or is_compact(vp)) else HUD_TOGGLE_H
	var top: float = commentary_rect(vp).position.y - 8.0 - h
	return Rect2(PANEL_MARGIN, maxf(top, scoreboard_rect(vp).end.y + 4.0), HUD_TOGGLE_W, h)


static func scoreboard_rect(vp: Vector2) -> Rect2:
	if is_compact(vp):
		var w: float = maxf(vp.x - (2.0 * PANEL_MARGIN + HudStatsPage.COMPACT_W + 10.0), 320.0)
		return Rect2(PANEL_MARGIN, 12.0, w, 86.0)
	return Rect2(vp.x * 0.5 - 320.0, 14.0, 640.0, 86.0)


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
