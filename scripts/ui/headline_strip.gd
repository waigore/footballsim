class_name HeadlineStrip
extends RefCounted


const EDGE := 24.0
const HEAD_H := 16.0
const HEAD_GAP := 6.0
const CARD_H := 84.0
const CARD_TOUCH_H := 108.0
const CARD_GAP := 12.0
const ROW_GAP := 8.0
const WIDE := 840.0
const MEDIUM := 600.0
const BOTTOM_GAP := 14.0
const CHIP_W := 74.0
const CHIP_H := 26.0


static func card_height(hub: bool, touch: bool) -> float:
	return maxf(CARD_TOUCH_H if touch else CARD_H, ceilf(HeadlineCard.min_height(hub, touch)))


static func head_height() -> float:
	return maxf(HEAD_H, ceilf(ChromeRhythm.box_h(UiTheme.bold(), HeadlinePool.HEAD_PX)))


static func layout(vp: Vector2, stories: Dictionary, y: float, touch: bool, hub: bool,
		interests: Dictionary = {}) -> Dictionary:
	var headlines: Array = stories.get("headlines", [])
	if headlines.is_empty():
		return {"items": [], "height": 0.0, "next_y": y}
	var left := EDGE
	var room: float = maxf(vp.x - EDGE * 2.0, 1.0)
	var items: Array = []
	var head_h := head_height()
	items.append({"id": "", "kind": "headline_head", "label": str(stories.get("title", "")),
		"rect": Rect2(left, y, room, head_h)})
	var top := y + head_h + HEAD_GAP
	var cols := 1
	if room >= WIDE:
		cols = 3
	elif room >= MEDIUM:
		cols = 2
	var card_w: float = (room - CARD_GAP * float(cols - 1)) / float(cols)
	if cols == 3 and headlines.size() == 1:
		card_w = (room - CARD_GAP) * 0.5
	var card_h := card_height(hub, touch)
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	for i in range(headlines.size()):
		var entry: Dictionary = headlines[i]
		var col := i % cols
		var row_i := int(i / cols)
		var x := left + float(col) * (card_w + CARD_GAP)
		var cy := top + float(row_i) * (card_h + ROW_GAP)
		var rect := Rect2(x, cy, card_w, card_h)
		var fx: Dictionary = entry.get("fixture", {})
		var fid := str(fx.get("id", ""))
		var home_club := str(fx.get("home_club_id", ""))
		var away_club := str(fx.get("away_club_id", ""))
		items.append({
			"id": ("fixture:" + fid) if hub else ("match:" + fid),
			"kind": "headline", "entry": entry, "hub": hub, "touch": touch, "rect": rect,
			"report": {"fixture": fx, "events": fx.get("events", [])},
			"home_ink": LeagueInterestMark.ink(interests, home_club),
			"away_ink": LeagueInterestMark.ink(interests, away_club),
		})
		if hub and str(fx.get("status", "")) != "played":
			var chip_rect := Rect2(rect.end.x - 10.0 - CHIP_W,
				rect.position.y + 10.0, CHIP_W, chip_h)
			items.append({"id": "toggle:" + fid, "kind": "headline_chip",
				"fixture": fx, "rect": chip_rect})
	var rows := int(ceil(float(headlines.size()) / float(cols)))
	var height: float = head_h + HEAD_GAP + float(rows) * card_h \
		+ float(maxi(rows - 1, 0)) * ROW_GAP
	return {"items": items, "height": height, "next_y": y + height + BOTTOM_GAP}
