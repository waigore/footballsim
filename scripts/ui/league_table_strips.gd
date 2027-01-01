class_name LeagueTableStrips
extends RefCounted


const CHIP_H := 24.0
const GAP := 8.0
const PAD := 16.0
const MIN_W := 44.0
const STRIP_H := 30.0
const NARROW_VP := 620.0
const FILTER_GAP := 6.0
const FILTER_IDS := ["all", "full", "fast"]
const GROUP_GAP := 6.0

var tab_scroll := 0.0
var tab_max := 0.0
var tab_band := Rect2()
var group_scroll := 0.0
var group_max := 0.0
var group_band := Rect2()
var _tab_seen := ""
var _group_seen := ""


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(CHIP_H, touch)


static func filter_h(vp: Vector2, has_fast: bool, touch: bool) -> float:
	if not has_fast or vp.x >= NARROW_VP:
		return 0.0
	return UiChrome.tap_h(CHIP_H, touch) + FILTER_GAP


static func strip_h(vp: Vector2, has_fast: bool, touch: bool) -> float:
	return maxf(STRIP_H, chip_h(touch)) + filter_h(vp, has_fast, touch)


static func group_row_h(touch: bool) -> float:
	return chip_h(touch) + GROUP_GAP


static func group_label(group: String, competition_id: String) -> String:
	var code := group.replace("Group ", "").strip_edges().to_upper()
	if LeagueTiers.country_of(competition_id) == "Italy":
		return "GIRONE " + code
	return "GROUP " + code


static func has_fast(comps: Array) -> bool:
	for comp in comps:
		if str((comp as Dictionary).get("detail", "")) == "fast":
			return true
	return false


static func counts(comps: Array) -> Dictionary:
	var full_n := 0
	var fast_n := 0
	for comp in comps:
		if str((comp as Dictionary).get("detail", "")) == "fast":
			fast_n += 1
		else:
			full_n += 1
	return {"full": full_n, "fast": fast_n, "total": comps.size()}


static func visible_comps(comps: Array, filter: String) -> Array:
	var full_rows: Array = []
	var fast_rows: Array = []
	for comp in comps:
		if str((comp as Dictionary).get("detail", "")) == "fast":
			fast_rows.append(comp)
		else:
			full_rows.append(comp)
	if filter == "fast":
		return fast_rows
	if filter == "full":
		return full_rows
	var out: Array = full_rows.duplicate()
	out.append_array(fast_rows)
	return out


static func current_tab(comps: Array, league_tab: String) -> String:
	for comp in comps:
		if str((comp as Dictionary).get("id", "")) == league_tab:
			return league_tab
	return str((comps[0] as Dictionary).get("id", "")) if not comps.is_empty() else ""


static func _scroll_state(widths: Array, view_w: float, selected: int, scroll: float,
		bring: bool, snap_zero := false) -> Dictionary:
	var n := float(widths.size())
	var total := GAP * (n - 1.0)
	for width in widths:
		total += float(width)
	var max_scroll := maxf(total - view_w, 0.0)
	if snap_zero and max_scroll < 1.0:
		max_scroll = 0.0
	var at := clampf(scroll, 0.0, max_scroll)
	if bring:
		var left := 0.0
		for i in range(selected):
			left += float(widths[i]) + GAP
		var right := left + float(widths[selected])
		if left < at:
			at = left
		elif right > at + view_w:
			at = right - view_w
		at = clampf(at, 0.0, max_scroll)
	return {"at": at, "max_scroll": max_scroll, "content": total}


static func _filter_items(stats: Dictionary, filter: String, touch: bool, narrow: bool,
		y: float) -> Dictionary:
	var items: Array = []
	var ch: float = chip_h(touch)
	var x := 24.0
	var chips_w := 0.0
	for fid in FILTER_IDS:
		var text := "ALL"
		if fid == "full":
			text = "FULL (%d)" % int(stats["full"])
		elif fid == "fast":
			text = "FAST (%d)" % int(stats["fast"])
		var w: float = maxf(ChromeRhythm.width(UiTheme.bold(), text,
			PinnedStrip.SWITCH_SIZE) + PAD, MIN_W)
		var chosen: bool = (filter == "" or filter == "all") if fid == "all" else filter == fid
		items.append({"id": "tbl:filter:" + fid, "kind": "choice", "label": text,
			"hint": "filter competition tabs", "selected": chosen, "pinned": true,
			"rect": Rect2(x, y, w, ch)})
		x += w + FILTER_GAP
		chips_w = x - 24.0
	var top: float = y + (ch + FILTER_GAP if narrow else 0.0)
	return {"items": items, "chips_w": chips_w, "top": top}


static func tabs(comps: Array, current: String, vp: Vector2, scroll := 0.0,
		bring := false, filter := "", touch := false) -> Dictionary:
	var blank := {"items": [], "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
		"content": 0.0, "cue_left": false, "cue_right": false}
	var stats := counts(comps)
	var has_f := int(stats["fast"]) > 0
	if comps.is_empty() or (comps.size() <= 1 and not has_f):
		return blank
	var ordered := visible_comps(comps, filter)
	if ordered.is_empty():
		ordered = visible_comps(comps, "")
	var narrow := vp.x < NARROW_VP
	var ch: float = chip_h(touch)
	var top := LeagueTableChrome.header_h(vp) + 2.0
	var items: Array = []
	var chips_w := 0.0
	if has_f:
		var built := _filter_items(stats, filter, touch, narrow, top)
		items.append_array(built["items"])
		chips_w = float(built["chips_w"])
		top = float(built["top"])
	var view_x: float = 24.0 if narrow else 24.0 + chips_w
	var view := Rect2(view_x, top, maxf(vp.x - 24.0 - view_x, 1.0), ch)
	if ordered.size() <= 1:
		return {"items": items, "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
			"content": 0.0, "cue_left": false, "cue_right": false}
	var specs: Array = []
	for comp in ordered:
		var row: Dictionary = comp
		var cid := str(row.get("id", ""))
		var fast := str(row.get("detail", "")) == "fast"
		var code := LeagueCompetitionLabels.competition_code(row)
		specs.append({"id": cid, "code": code,
			"label": code + (" · FAST" if fast else ""), "fast": fast,
			"name": str(row.get("name", row.get("short", cid)))})
	var n := float(maxi(specs.size(), 1))
	var equal: float = (view.size.x - GAP * (n - 1.0)) / n
	var widths: Array = []
	for spec in specs:
		var need: float = ChromeRhythm.width(UiTheme.bold(), str(spec["label"]),
			PinnedStrip.SWITCH_SIZE) + PAD
		var w: float = maxf(equal, maxf(need, MIN_W))
		w = ceilf(w * 4.0) / 4.0
		widths.append(w)
	var selected := 0
	for i in range(specs.size()):
		if str(specs[i]["id"]) == current:
			selected = i
	var state := _scroll_state(widths, view.size.x, selected, scroll, bring)
	var at := float(state["at"])
	var max_scroll := float(state["max_scroll"])
	var total := float(state["content"])
	items.append({"id": "", "kind": "band", "pinned": true,
		"rect": Rect2(0.0, view.position.y, vp.x, ch), "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5})
	var x: float = view.position.x - at
	for i in range(specs.size()):
		var spec: Dictionary = specs[i]
		items.append({"id": "tbl:league:" + str(spec["id"]), "kind": "choice",
			"label": str(spec["label"]), "hint": str(spec["name"]),
			"fast": bool(spec["fast"]),
			"selected": str(spec["id"]) == current, "pinned": true, "in_band": true,
			"clip": view, "rect": Rect2(x, view.position.y, float(widths[i]), ch)})
		x += float(widths[i]) + GAP
	return {"items": items, "scroll": at, "max_scroll": max_scroll, "view": view,
		"content": total, "cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}


static func group_tabs(groups: Array, competition_id: String, current: String,
		vp: Vector2, touch: bool, offset: float, scroll := 0.0,
		bring := false) -> Dictionary:
	var h: float = chip_h(touch)
	var view := Rect2(24.0, LeagueTableChrome.header_h(vp) + 2.0 + offset,
		maxf(vp.x - 48.0, 1.0), h)
	var blank := {"items": [], "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
		"cue_left": false, "cue_right": false}
	if groups.size() <= 1:
		return blank
	var n := float(groups.size())
	var equal := (view.size.x - GAP * (n - 1.0)) / n
	var widths: Array = []
	for raw in groups:
		var gid := str(raw)
		var need: float = ChromeRhythm.width(UiTheme.bold(),
			group_label(gid, competition_id), PinnedStrip.SWITCH_SIZE) + PAD
		var want: float = maxf(need, MIN_W)
		var w: float = equal if equal >= want else ceilf(want * 4.0) / 4.0
		widths.append(w)
	var selected := 0
	for i in range(groups.size()):
		if str(groups[i]) == current:
			selected = i
	var state := _scroll_state(widths, view.size.x, selected, scroll, bring, true)
	var at := float(state["at"])
	var max_scroll := float(state["max_scroll"])
	var items: Array = [{"id": "", "kind": "band", "pinned": true, "group_band": true,
		"rect": Rect2(0.0, view.position.y, vp.x, h), "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}]
	var x: float = view.position.x - at
	for i in range(groups.size()):
		var gid := str(groups[i])
		items.append({"id": "tbl:group:" + gid, "kind": "choice",
			"label": group_label(gid, competition_id), "selected": gid == current,
			"pinned": true, "in_band": true, "group_band": true, "clip": view,
			"rect": Rect2(x, view.position.y, float(widths[i]), h)})
		x += float(widths[i]) + GAP
	return {"items": items, "scroll": at, "max_scroll": max_scroll, "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}


func apply_tabs(items: Array, comps: Array, show_band: bool, detail_filter: String,
		league_tab: String, vp: Vector2, touch: bool) -> void:
	var shown := visible_comps(comps, detail_filter)
	var current := current_tab(shown, league_tab)
	var seen_key := "%s|%s" % [current, detail_filter]
	if show_band:
		var strip := tabs(comps, current, vp, tab_scroll, seen_key != _tab_seen,
			detail_filter, touch)
		tab_scroll = float(strip["scroll"])
		tab_max = float(strip["max_scroll"])
		tab_band = strip["view"] as Rect2
		items.append_array(strip["items"] as Array)
	else:
		tab_scroll = 0.0
		tab_max = 0.0
		tab_band = Rect2()
	_tab_seen = seen_key


func apply_groups(items: Array, groups: Array, grouped: bool, competition_id: String,
		group_tab: String, vp: Vector2, touch: bool, offset: float) -> void:
	if grouped:
		var strip := group_tabs(groups, competition_id, group_tab, vp, touch, offset,
			group_scroll, group_tab != _group_seen)
		group_scroll = float(strip["scroll"])
		group_max = float(strip["max_scroll"])
		group_band = strip["view"] as Rect2
		items.append_array(strip["items"] as Array)
		_group_seen = group_tab
	else:
		group_scroll = 0.0
		group_max = 0.0
		group_band = Rect2()
		_group_seen = ""
