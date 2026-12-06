class_name HudLayout
extends RefCounted


const PANEL_MARGIN := 24.0

const DESIGN_H := 900.0
const COMPACT_H := 620.0
const COMPACT_STATS_W := 240.0

const CONTROL_W := 108.0
const CONTROL_GAP := 6.0
const CONTROL_H := 46.0


const CONTROL_COUNT := 8


const CONTROL_COUNT_TOUCH := 9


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


static func control_count(vp: Vector2, touch := false) -> int:
	return CONTROL_COUNT_TOUCH if (touch or is_compact(vp)) else CONTROL_COUNT


static func controls_per_row(vp: Vector2, touch := false) -> int:
	var n := control_count(vp, touch)
	var k := n
	while k > 1:
		var avail: float = vp.x - 2.0 * PANEL_MARGIN - CONTROL_GAP * float(k - 1)
		if avail / float(k) >= 44.0:
			break
		k -= 1
	return k

static func control_rows(vp: Vector2, touch := false) -> int:
	var per := controls_per_row(vp, touch)
	return int(ceil(float(control_count(vp, touch)) / float(per)))

static func control_width(vp: Vector2, touch := false) -> float:
	var per := controls_per_row(vp, touch)
	var avail: float = vp.x - 2.0 * PANEL_MARGIN - CONTROL_GAP * float(per - 1)
	return minf(CONTROL_W, avail / float(per))

static func marker_block(vp: Vector2, touch: bool, lift: float) -> Rect2:
	if lift >= 1.0:
		return Rect2()
	var r := controls_rect(vp, touch)
	r.position.y += HUD_SLIDE_BOTTOM * lift
	return r

static func controls_rect(vp: Vector2, touch := false) -> Rect2:
	var per := controls_per_row(vp, touch)
	var w := control_width(vp, touch)
	var rows := control_rows(vp, touch)
	var total: float = w * float(mini(per, control_count(vp, touch))) + CONTROL_GAP * float(mini(per, control_count(vp, touch)) - 1)
	var h: float = CONTROL_H * float(rows) + CONTROL_GAP * float(rows - 1)
	return Rect2(vp.x * 0.5 - total * 0.5, vp.y - 20.0 - h, total, h)

static func commentary_rect(vp: Vector2) -> Rect2:
	return Rect2(PANEL_MARGIN, vp.y - 126.0, minf(620.0, vp.x - 2.0 * PANEL_MARGIN), 52.0)


static func hud_toggle_rect(vp: Vector2, touch := false) -> Rect2:
	var h: float = HUD_TOGGLE_TAP if (touch or is_compact(vp)) else HUD_TOGGLE_H
	var top: float = commentary_rect(vp).position.y - 8.0 - h
	return Rect2(PANEL_MARGIN, maxf(top, scoreboard_rect(vp).end.y + 4.0), HUD_TOGGLE_W, h)


static func scoreboard_rect(vp: Vector2) -> Rect2:
	if is_compact(vp):
		var w: float = maxf(vp.x - (2.0 * PANEL_MARGIN + COMPACT_STATS_W + 10.0), 320.0)
		return Rect2(PANEL_MARGIN, 12.0, w, 86.0)
	return Rect2(vp.x * 0.5 - 320.0, 14.0, 640.0, 86.0)


static func pitch_band(vp: Vector2, touch := false) -> Rect2:
	var top: float = scoreboard_rect(vp).end.y + 27.0
	var bottom: float = controls_rect(vp, touch).position.y
	return Rect2(PANEL_MARGIN, top, vp.x - 2.0 * PANEL_MARGIN, maxf(bottom - top, 80.0))


static func pitch_fit(vp_logical: Vector2, scale: float, touch := false) -> Dictionary:
	var fit := minf(vp_logical.y / 102.0, (vp_logical.x - 40.0) / 135.0)
	var band := pitch_band(vp_logical / maxf(scale, 0.001), touch)
	var band_fit: float = band.size.y * scale / 76.0
	var offset := 0.0
	if band_fit < fit:
		fit = band_fit
		var band_mid: float = (band.position.y + band.size.y * 0.5) * scale
		offset = (band_mid - vp_logical.y * 0.5) / maxf(fit, 0.001)
	return {"zoom": maxf(fit, 3.0), "offset": offset}
