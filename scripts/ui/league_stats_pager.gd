extends RefCounted


const CHIP_H := 30.0
const BUTTON_W := 88.0
const GAP := 8.0


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.pitch(CHIP_H, UiTheme.bold(),
		StatsBoard.CHIP_SIZE), touch)


static func items(view: Dictionary, width: float, y: float, touch: bool) -> Array:
	var pages := int(view.get("hub_total_pages", 0))
	if pages <= 1:
		return []
	var page := clampi(int(view.get("hub_page", 0)), 0, pages - 1)
	var total := int(view.get("hub_total", 0))
	var h: float = chip_h(touch)
	var door_w: float = UiChrome.tap_h(BUTTON_W, touch)
	var prev_id := "statspage:-1" if page > 0 else ""
	var next_id := "statspage:1" if page < pages - 1 else ""
	var first := page * StatCohortIndex.PAGE_SIZE + 1
	var last := mini((page + 1) * StatCohortIndex.PAGE_SIZE, total)
	var full := "PAGE %d / %d · %d–%d OF %s" % [page + 1, pages, first, last,
		_thousands(total)]
	var short := "PAGE %d / %d" % [page + 1, pages]
	var centre_w: float = maxf(width - door_w * 2.0 - GAP * 2.0, 60.0)
	var label := full
	if UiChrome.text_width(UiTheme.bold(), full, StatsBoard.CHIP_SIZE) > centre_w:
		label = short
	return [
		{"id": prev_id, "kind": "chip", "label": "< PREV", "disabled": page <= 0,
			"rect": Rect2(24.0, y, door_w, h)},
		{"id": next_id, "kind": "chip", "label": "NEXT >", "disabled": page >= pages - 1,
			"rect": Rect2(24.0 + width - door_w, y, door_w, h)},
		{"id": "", "kind": "stepper", "label": label,
			"rect": Rect2(24.0 + door_w + GAP, y, centre_w, h)},
	]


static func _thousands(value: int) -> String:
	var text := str(maxi(value, 0))
	var out := ""
	while text.length() > 3:
		out = "," + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return text + out
