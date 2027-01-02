class_name HudControlsPage
extends RefCounted


const W := 108.0
const GAP := 6.0
const H := 46.0
const MIN_H := 44.0
const COUNT := 8
const COUNT_TOUCH := 9
const LABEL_ROLE := &"label"
const HINT_ROLE := &"caption"
const PAD_Y := 9.0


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


static func height(_touch := false) -> float:
	var font: Font = UiTypography.font(LABEL_ROLE)
	var stack: float = ChromeRhythm.box_h(font, LABEL_ROLE, &"hud") + 6.0 \
		+ ChromeRhythm.box_h(font, HINT_ROLE, &"hud")
	return maxf(maxf(H, MIN_H), stack + 6.0)


static func label_baseline(top: float, touch_slot: bool, slot_h: float = 0.0) -> float:
	var font: Font = UiTypography.font(LABEL_ROLE)
	if touch_slot:
		return top + slot_h * 0.5 \
			+ (ChromeRhythm.ascent(font, LABEL_ROLE, &"hud") \
				- ChromeRhythm.descent(font, LABEL_ROLE, &"hud")) * 0.5
	return top + PAD_Y + ChromeRhythm.ascent(font, LABEL_ROLE, &"hud")


static func hint_baseline(top: float) -> float:
	var font: Font = UiTypography.font(HINT_ROLE)
	var label_font: Font = UiTypography.font(LABEL_ROLE)
	return top + PAD_Y + ChromeRhythm.box_h(label_font, LABEL_ROLE, &"hud") + 2.0 \
		+ ChromeRhythm.ascent(font, HINT_ROLE, &"hud")


static func rect(vp: Vector2, touch := false) -> Rect2:
	var per := per_row(vp, touch)
	var bw := width(vp, touch)
	var n := count(vp, touch)
	var total: float = bw * float(mini(per, n)) + GAP * float(mini(per, n) - 1)
	var row_h: float = height(touch)
	var h: float = row_h * float(rows(vp, touch)) + GAP * float(rows(vp, touch) - 1)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var gap: float = 6.0 if (touch or HudLayout.is_compact(vp)) else 20.0
	return Rect2(vp.x * 0.5 - total * 0.5, floor_y - gap - h, total, h)


static func marker_block(vp: Vector2, touch: bool, lift: float) -> Rect2:
	if lift >= 1.0:
		return Rect2()
	var r := rect(vp, touch)
	r.position.y += HudLayout.HUD_SLIDE_BOTTOM * lift
	return r
