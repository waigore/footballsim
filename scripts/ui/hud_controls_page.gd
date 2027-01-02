class_name HudControlsPage
extends RefCounted


const W := 108.0
const GAP := 6.0
const H := 46.0
const COUNT := 8
const COUNT_TOUCH := 9


static func count(vp: Vector2, touch := false) -> int:
	return COUNT_TOUCH if (touch or HudLayout.is_compact(vp)) else COUNT


static func per_row(vp: Vector2, touch := false) -> int:
	var n := count(vp, touch)
	var k := n
	while k > 1:
		var avail: float = vp.x - 2.0 * HudLayout.PANEL_MARGIN - GAP * float(k - 1)
		if avail / float(k) >= 44.0:
			break
		k -= 1
	return k


static func rows(vp: Vector2, touch := false) -> int:
	var per := per_row(vp, touch)
	return int(ceil(float(count(vp, touch)) / float(per)))


static func width(vp: Vector2, touch := false) -> float:
	var per := per_row(vp, touch)
	var avail: float = vp.x - 2.0 * HudLayout.PANEL_MARGIN - GAP * float(per - 1)
	return minf(W, avail / float(per))


static func height() -> float:
	var label_h: float = HudLayout.line_h(&"label")
	var hint_h: float = HudLayout.line_h(&"caption")
	return maxf(H, ceilf(label_h + 2.0 + hint_h + 14.0))


static func rect(vp: Vector2, touch := false) -> Rect2:
	var per := per_row(vp, touch)
	var bw := width(vp, touch)
	var n := count(vp, touch)
	var total: float = bw * float(mini(per, n)) + GAP * float(mini(per, n) - 1)
	var h: float = height() * float(rows(vp, touch)) + GAP * float(rows(vp, touch) - 1)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var gap: float = 6.0 if (touch or HudLayout.is_compact(vp)) else 20.0
	return Rect2(vp.x * 0.5 - total * 0.5, floor_y - gap - h, total, h)


static func marker_block(vp: Vector2, touch: bool, lift: float) -> Rect2:
	if lift >= 1.0:
		return Rect2()
	var r := rect(vp, touch)
	r.position.y += HudLayout.HUD_SLIDE_BOTTOM * lift
	return r
