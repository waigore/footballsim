class_name LeagueTableView
extends RefCounted

const ACTION_AUTHORITY := {
	"tbl:filter:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tbl:group:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tbl:league:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tbl:mode:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tbl:sort:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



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
var strips := LeagueTableStrips.new()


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
	var has_fast := LeagueTableStrips.has_fast(comps)
	var show_band := comps.size() > 1 or has_fast
	var tab_h: float = LeagueTableStrips.strip_h(vp, has_fast, touch) if show_band else 0.0
	var group_h: float = LeagueTableStrips.group_row_h(touch) if grouped else 0.0
	var extra: float = LeagueTableHead.arrow_extra(places, reading == FULL, order.key,
		order.dir, touch)
	var base := LeagueTableChrome.header_h(vp)
	var top: float = LeagueTableHead.rows_top(reading == FULL, touch, tab_h + group_h, extra,
		base)
	var items: Array = []
	if bool(view.get("fast_notice", false)):
		view["notice"] = LeagueTableChrome.fast_notice(vp)
	strips.apply_tabs(items, comps, show_band, detail_filter, league_tab, vp, touch)
	strips.apply_groups(items, groups, grouped, str(view.get("league_tab", "")),
		group_tab, vp, touch, tab_h)
	items.append_array(LeagueTableHead.cells(places, reading == FULL, order.key, touch,
		tab_h + group_h, order.dir, extra, base))
	if reading == FORM:
		items.append(LeagueTableLayout.form_caption(places, row_w, top))
		top += LeagueFormColumns.CAPTION_H
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var splits := LeagueTableSplits.dividers(view, order, rows)
	items.append_array(LeagueTableLayout.rows(rows, places, interest, view, top, row_h, row_w,
		-1, 0.0, "", false, reading == FULL, splits, view.get("zones", {}),
		view.get("markers", {})))
	items.append({"id": "back", "kind": "button", "label": "BACK", "pinned": true,
		"rect": LeagueExtra.back_rect(touch)})
	var has_finals := (view.get("rules", {}) as Dictionary).has("finals")
	var actions: Dictionary = LeagueTableChrome.header_actions(vp, touch, has_finals)
	var rules_rect: Rect2 = actions["rules"]
	var detail_rect: Rect2 = actions["detail"]
	items.append({"id": "detail:open", "kind": "button", "label": "DETAIL", "pinned": true,
		"rect": detail_rect})
	items.append({"id": "rules:open", "kind": "button", "label": "RULES", "pinned": true,
		"rect": rules_rect})
	if has_finals:
		items.append({"id": "cupbracket:%s" % str(view.get("league_tab", "")), "kind": "button",
			"label": "FINALS", "pinned": true,
			"rect": actions["finals"]})
	items.append_array(LeagueTableLayout.mode_bar(reading, vp, touch,
		bool(view.get("bar_shown", true))))
	board.settle(items, reading)
	return items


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
	var pitched := ChromeRhythm.pitch(ROW_H, UiTheme.bold(), TableRow.CLUB_WIDE)
	if bool(view.get("touch", false)):
		return maxf(TAP_ROW_H, maxf(pitched, ChromeRhythm.pitch(TAP_ROW_H, UiTheme.bold(),
			TableRow.CLUB_WIDE)))
	return pitched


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


func _press_filter(wanted: String, _save: LeagueSave) -> bool:
	if not ["all", "full", "fast"].has(wanted) or wanted == detail_filter:
		return false
	detail_filter = wanted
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
