class_name LeagueTableGroups
extends RefCounted


const CHIP_H := 24.0
const GAP := 8.0
const PAD := 16.0
const MIN_W := 44.0
const ROW_GAP := 6.0


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(CHIP_H, touch)


static func row_h(touch: bool) -> float:
	return chip_h(touch) + ROW_GAP


static func label(group: String, competition_id: String) -> String:
	var code := group.replace("Group ", "").strip_edges().to_upper()
	if LeagueTiers.country_of(competition_id) == "Italy":
		return "GIRONE " + code
	return "GROUP " + code


static func tabs(groups: Array, competition_id: String, current: String, vp: Vector2,
		touch: bool, offset: float, scroll := 0.0, bring := false) -> Dictionary:
	var h := chip_h(touch)
	var view := Rect2(24.0, LeagueTableChrome.header_h(vp) + 2.0 + offset,
		maxf(vp.x - 48.0, 1.0), h)
	var blank := {"items": [], "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
		"cue_left": false, "cue_right": false}
	if groups.size() <= 1:
		return blank
	var n := float(groups.size())
	var equal := (view.size.x - GAP * (n - 1.0)) / n
	var widths: Array = []
	var total := GAP * (n - 1.0)
	for raw in groups:
		var gid := str(raw)
		var need: float = ChromeRhythm.width(UiTheme.bold(), label(gid, competition_id),
			PinnedStrip.SWITCH_SIZE) + PAD
		var want: float = maxf(need, MIN_W)
		var w: float = equal if equal >= want else ceilf(want * 4.0) / 4.0
		widths.append(w)
		total += w
	var max_scroll := maxf(total - view.size.x, 0.0)
	if max_scroll < 1.0:
		max_scroll = 0.0
	var at := clampf(scroll, 0.0, max_scroll)
	if bring:
		var selected := 0
		for i in range(groups.size()):
			if str(groups[i]) == current:
				selected = i
		var left := 0.0
		for i in range(selected):
			left += float(widths[i]) + GAP
		var right := left + float(widths[selected])
		if left < at:
			at = left
		elif right > at + view.size.x:
			at = right - view.size.x
		at = clampf(at, 0.0, max_scroll)
	var items: Array = [{"id": "", "kind": "band", "pinned": true, "group_band": true,
		"rect": Rect2(0.0, view.position.y, vp.x, h), "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}]
	var x := view.position.x - at
	for i in range(groups.size()):
		var gid := str(groups[i])
		items.append({"id": "tbl:group:" + gid, "kind": "choice",
			"label": label(gid, competition_id), "selected": gid == current,
			"pinned": true, "in_band": true, "group_band": true, "clip": view,
			"rect": Rect2(x, view.position.y, float(widths[i]), h)})
		x += float(widths[i]) + GAP
	return {"items": items, "scroll": at, "max_scroll": max_scroll, "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}
