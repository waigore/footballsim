class_name LeagueMarketPager
extends RefCounted


const BAR_H := 26.0


static func band(items: Array, lane: SheetLane, page: Dictionary, prefix: String,
		touch: bool) -> void:
	if int(page.get("pages", 1)) <= 1:
		return
	var index := int(page.get("page", 0))
	var pages := int(page.get("pages", 1))
	var key := str(page.get("key", ""))
	var h: float = UiChrome.tap_h(BAR_H, touch)
	var box := lane.rect(h)
	lane.skip(h + 4.0)
	var door_w: float = UiChrome.tap_h(84.0, touch)
	items.append({"id": "%s:prev" % prefix if index > 0 else "", "kind": "button",
		"label": "< PREV", "rect": Rect2(box.position.x, box.position.y, door_w, h),
		"disabled": index <= 0})
	items.append({"id": "%s:next" % prefix if index < pages - 1 else "", "kind": "button",
		"label": "NEXT >", "rect": Rect2(box.end.x - door_w, box.position.y, door_w, h),
		"disabled": index >= pages - 1})
	items.append({"id": "", "kind": "note",
		"label": "%s · PAGE %d / %d" % [key.to_upper().replace("_", " "), index + 1, pages],
		"rect": Rect2(box.position.x + door_w + 8.0, box.position.y,
			maxf(box.size.x - door_w * 2.0 - 16.0, 60.0), h)})
