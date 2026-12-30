class_name LeagueTableView
extends RefCounted


const COMPACT := LeagueTableLayout.COMPACT
const FULL := LeagueTableLayout.FULL
const FORM := LeagueTableLayout.FORM
const MODES := [COMPACT, FULL, FORM]

const META_MODE := "table_mode"
const META_SORT := LeagueTableSort.META_SORT
const META_DIR := LeagueTableSort.META_DIR
const META_GROUP := "table_group"

const ROW_H := 22.0
const TAP_ROW_H := 49.0
const ZONE_BAND_W := 4.0
const THREE_BANDS := {14: "GSL", 16: "CZ1"}
const TAB_H := LeagueTableLayout.TAB_H

const COMPACT_COLS := LeagueColumns.COMPACT_COLS
const FORM_COLS := LeagueFormColumns.FORM_COLS
const FORM_CAPTION := LeagueFormColumns.FORM_CAPTION
const FULL_COLS := LeagueColumns.FULL_COLS


var mode := ""
var order := LeagueTableSort.new()
var league_tab := ""
var group_tab := ""
var detail_filter := "all"
var cache := {}
var names := InterestNames.new()
var board := TableBoard.new()
var tab_scroll := 0.0
var tab_max := 0.0
var tab_band := Rect2()
var _tab_seen := ""
var group_scroll := 0.0
var group_max := 0.0
var group_band := Rect2()
var _group_seen := ""


func attach(save: LeagueSave) -> void:
	mode = ""
	league_tab = ""
	detail_filter = "all"
	if save == null:
		order.attach(null)
		return
	var saved_mode := str(save.read_meta().get(META_MODE, ""))
	mode = saved_mode if MODES.has(saved_mode) else ""
	order.attach(save)


static func columns(reading: String) -> Array:
	return LeagueTableLayout.columns(reading)


static func numeric(cols: Array) -> int:
	return LeagueColumns.numeric(cols)


func layout(vp: Vector2, view: Dictionary) -> Array:
	var reading := _reading(vp)
	var table_rows: Array = view.get("table", [])
	var groups := group_ids(table_rows)
	var grouped := groups.size() > 1
	var shown := _group_rows(table_rows, groups, grouped)
	var rows := order.ordered(shown, columns(reading))
	var row_h := row_height(view)
	var row_w := maxf(vp.x - 48.0, LeagueTableLayout.min_row(reading))
	var places := LeagueTableLayout.places(Rect2(24.0, 0.0, row_w, row_h), reading, rows)
	var comps: Array = view.get("competitions", [])
	var touch := bool(view.get("touch", false))
	var has_fast := LeagueTableLayout.has_fast(comps)
	var filter_h: float = LeagueTableLayout.filter_h(vp, has_fast, touch)
	var show_band := comps.size() > 1 or has_fast
	var tab_h: float = (TAB_H + filter_h) if show_band else 0.0
	var group_h: float = LeagueTableGroups.row_h(touch) if grouped else 0.0
	var extra: float = LeagueTableHead.arrow_extra(places, reading == FULL, order.key,
		order.dir, touch)
	var base := LeagueTableChrome.header_h(vp)
	var top: float = LeagueTableHead.rows_top(reading == FULL, touch, tab_h + group_h, extra,
		base)
	var items: Array = []
	if bool(view.get("fast_notice", false)):
		view["notice"] = LeagueTableChrome.fast_notice(vp)
	var shown_comps := LeagueTableLayout.visible_comps(comps, detail_filter)
	var current := LeagueTableLayout.current_tab(shown_comps, league_tab)
	var seen_key := "%s|%s" % [current, detail_filter]
	var strip: Dictionary = {}
	if show_band:
		strip = LeagueTableLayout.tabs(comps, current, vp, tab_scroll, seen_key != _tab_seen,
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
	if grouped:
		var group_strip := LeagueTableGroups.tabs(groups, str(view.get("league_tab", "")),
			group_tab, vp, touch, tab_h, group_scroll, group_tab != _group_seen)
		group_scroll = float(group_strip["scroll"])
		group_max = float(group_strip["max_scroll"])
		group_band = group_strip["view"] as Rect2
		items.append_array(group_strip["items"] as Array)
	else:
		group_scroll = 0.0
		group_max = 0.0
		group_band = Rect2()
	_group_seen = group_tab if grouped else ""
	items.append_array(LeagueTableHead.cells(places, reading == FULL, order.key, touch,
		tab_h + group_h, order.dir, extra, base))
	if reading == FORM:
		items.append(LeagueTableLayout.form_caption(places, row_w, top))
		top += LeagueFormColumns.CAPTION_H
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var splits := _split_dividers(view, order, rows)
	items.append_array(LeagueTableLayout.rows(rows, places, interest, view, top, row_h, row_w,
		-1, 0.0, "", false, reading == FULL, splits, view.get("zones", {}),
		view.get("markers", {})))
	items.append({"id": "back", "kind": "button", "label": "BACK", "pinned": true,
		"rect": LeagueExtra.back_rect(touch)})
	var rules_rect := LeagueExtra.primary_rect(vp, 96.0, touch)
	var detail_rect := Rect2(rules_rect.position.x - rules_rect.size.x - 8.0,
		rules_rect.position.y, rules_rect.size.x, rules_rect.size.y)
	items.append({"id": "detail:open", "kind": "button", "label": "DETAIL", "pinned": true,
		"rect": detail_rect})
	items.append({"id": "rules:open", "kind": "button", "label": "RULES", "pinned": true,
		"rect": rules_rect})
	if (view.get("rules", {}) as Dictionary).has("finals"):
		items.append({"id": "cupbracket:%s" % str(view.get("league_tab", "")), "kind": "button",
			"label": "FINALS", "pinned": true,
			"rect": Rect2(detail_rect.position.x - detail_rect.size.x - 8.0,
				detail_rect.position.y, detail_rect.size.x, detail_rect.size.y)})
	items.append_array(LeagueTableLayout.mode_bar(reading, vp, touch,
		bool(view.get("bar_shown", true))))
	board.settle(items, reading)
	return items


static func _split_divider(view: Dictionary, order: LeagueTableSort, rows: Array) -> Dictionary:
	var marks := _split_dividers(view, order, rows)
	return marks[0] if not marks.is_empty() else {}


static func _split_dividers(view: Dictionary, order: LeagueTableSort, rows: Array) -> Array:
	if order.key != "":
		return []
	var rules: Dictionary = view.get("rules", {})
	if int(rules.get("split_after", 0)) <= 0:
		return []
	var bands: Variant = rules.get("split_bands", [])
	if bands is Array and (bands as Array).size() >= 3 and THREE_BANDS.has(rows.size()):
		return _three_bands(bands, rows.size(), int(rules.get("split_after", 0)))
	var after := int(rules.get("split_after", 0))
	var cid := str(view.get("league_tab", ""))
	if IsraeliSplit.META.has(cid):
		return israeli_divider(cid, after)
	if rows.size() != 12:
		return []
	if cid == "SSL":
		var locked := not TwoBandSplit.locked(LeagueSave.current, cid).is_empty()
		var label := "CHAMPIONSHIP / RELEGATION SPLIT AFTER MD %d" % after
		if locked:
			label = "CHAMPIONSHIP (1–6) / RELEGATION (7–12)"
		return [{"after": 6, "height": 18.0, "locked": locked, "label": label}]
	if DanishSplit.META.has(cid):
		var locked := not DanishSplit.locked(LeagueSave.current, cid).is_empty()
		var upper := "CHAMPIONSHIP" if cid == "DSL" else "PROMOTION"
		var lower := "QUALIFICATION" if cid == "DSL" else "RELEGATION"
		var label := "%s / %s SPLIT AFTER MD %d" % [upper, lower, after]
		if locked:
			label = "%s (1–6) / %s (7–12)" % [upper, lower]
		return [{"after": 6, "height": 18.0, "locked": locked, "label": label}]
	var korea := str(rules.get("cycle", "")) == SeasonHemisphere.KOREA
	var locked := not _split_lock(after, korea).is_empty()
	var label := "TOP SIX / BOTTOM SIX" if locked else "TOP 6 / BOTTOM 6 SPLIT AFTER MD %d" % after
	if korea:
		label = "FINAL A / FINAL B LOCKED" if locked \
			else "FINAL A / FINAL B SPLIT AFTER MD %d" % after
	return [{"after": 6, "height": 18.0, "locked": locked, "label": label}]


static func israeli_divider(cid: String, after: int) -> Array:
	var locked := not IsraeliSplit.locked(LeagueSave.current, cid).is_empty()
	var upper: String = "CHAMPIONSHIP" if cid == "IPL" else "PROMOTION"
	var label: String = "%s / RELEGATION SPLIT AFTER MD %d" % [upper, after]
	if locked and cid == "IPL":
		label = "CHAMPIONSHIP 1–6 (36 MDs) / RELEGATION 7–14 (33 MDs)"
	elif locked:
		label = "PROMOTION 1–8 / RELEGATION 9–16 (37 MDs)"
	var sizes: Dictionary = IsraeliSplit.SIZES.get(cid, {})
	return [{"after": int(sizes.get("top", 6)), "height": 18.0, "locked": locked,
		"label": label}]


static func _split_lock(after: int, korea := false) -> Dictionary:
	if korea:
		return TwoBandSplit.locked(LeagueSave.current, "KL1")
	if after == AustrianSplit.AFTER:
		return AustrianSplit.locked(LeagueSave.current, AustrianSplit.ABL)
	return TwoBandSplit.locked(LeagueSave.current, "SPL")


static func _three_bands(bands: Array, clubs: int, after: int) -> Array:
	var czech := str(THREE_BANDS[clubs]) == CzechSplit.CZ1
	var lock: Dictionary = GreekSplit.locked(LeagueSave.current, GreekSplit.GSL)
	if czech:
		lock = CzechSplit.locked(LeagueSave.current, CzechSplit.CZ1)
	return band_marks(bands, clubs, after, not lock.is_empty(), czech)


static func band_marks(bands: Array, clubs: int, after: int, locked: bool, czech: bool) -> Array:
	var first := int(bands[0])
	var second := first + int(bands[1])
	var top := "1-%d" % first
	var mid := "%d-%d" % [first + 1, second]
	var low := "%d-%d" % [second + 1, clubs]
	var upper := "SPLIT AFTER MD %d · %s / %s" % [after, top, mid]
	var lower := "SPLIT AFTER MD %d · %s / %s" % [after, mid, low]
	if locked:
		upper = "%s / %s LOCKED" % [top, mid]
		lower = "%s LOCKED / %s" % [mid, low]
	if locked and not czech:
		upper += " · %s HALVED PTS" % mid
	return [
		{"after": first, "height": 18.0, "locked": locked, "label": upper},
		{"after": second, "height": 18.0, "locked": locked, "label": lower},
	]


static func group_ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		var group := str((row as Dictionary).get("group", ""))
		if group != "" and not out.has(group):
			out.append(group)
	return out


func _group_rows(rows: Array, groups: Array, grouped: bool) -> Array:
	if not grouped:
		group_tab = ""
		return rows
	if group_tab == "" or not groups.has(group_tab):
		group_tab = str(groups[0])
	var out: Array = []
	for row in rows:
		if str((row as Dictionary).get("group", "")) == group_tab:
			out.append(row)
	return out


static func row_height(view: Dictionary) -> float:
	return TAP_ROW_H if bool(view.get("touch", false)) else ROW_H


func _reading(vp: Vector2) -> String:
	if mode == "":
		mode = COMPACT if LeagueChrome.compact(vp) else FULL
	return mode


func ordered(rows: Array) -> Array:
	return order.ordered(rows, columns(mode if mode != "" else COMPACT))


func press(id: String, save: LeagueSave) -> bool:
	if id.begins_with("tbl:league:"):
		return _press_league(id.substr(11))
	if id.begins_with("tbl:group:"):
		return _press_group(id.substr(10))
	if id.begins_with("tbl:sort:"):
		return order.press(id.substr(9), save)
	if id.begins_with("tbl:filter:"):
		return _press_filter(id.substr(11), save)
	if not id.begins_with("tbl:mode:"):
		return false
	return _press_mode(id.substr(9), save)


static func _first_for(save: LeagueSave, filter: String) -> String:
	if save == null:
		return ""
	for raw in save.actives:
		var cid := str(raw)
		if filter == "all" or save.detail_of(cid) == filter:
			return cid
	return ""


func _press_filter(wanted: String, save: LeagueSave) -> bool:
	if not ["all", "full", "fast"].has(wanted) or wanted == detail_filter:
		return false
	detail_filter = wanted
	if save != null and wanted != "all" \
			and (league_tab == "" or save.detail_of(league_tab) != wanted):
		league_tab = _first_for(save, wanted)
	return true


func _press_league(tab: String) -> bool:
	if tab == league_tab:
		return false
	league_tab = tab
	group_tab = ""
	return true


func _press_group(group: String) -> bool:
	if group == group_tab:
		return false
	group_tab = group
	return true


func _press_mode(wanted: String, save: LeagueSave) -> bool:
	var current: String = mode if mode != "" else COMPACT
	if not MODES.has(wanted) or wanted == current:
		return false
	mode = wanted
	_store(save, META_MODE, mode)
	return true


func _store(save: LeagueSave, key: String, value: String) -> void:
	if save != null:
		save.put_meta(key, value)


# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints: DateHints) -> void:
	LeagueTableChrome.draw(c, vp, fonts, view, hints)


static func club_label(row: Dictionary) -> String:
	return LeagueColumns.club_label(row)

# gd-tools: no cover end
