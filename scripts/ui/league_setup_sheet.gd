class_name LeagueSetupSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H
const REMOVE_W := 88.0
const ALERT_W := 94.0
const CHIP_H := 28.0
const CHIP_GAP := 6.0
const TICK_H := 34.0
const AUTO_H := 42.0
const PICKER_CAP := 10
const PICKER_CAP_TOUCH := 7
const PICKER_GAP := 2.0
const MODE := "setup"


var hints := DateHints.new()

var names := InterestNames.new()

var strip := InterestBoard.new()

var confirm := LeagueSetupConfirm.new()

var query := ""
var league := ""
var picker_open := false
var picker_mark := ""
var tab := "pick"
var alerts := ""


func reset() -> void:
	query = ""
	league = ""
	picker_open = false
	picker_mark = ""
	tab = "pick"
	alerts = ""


func type_key(code: int, unicode: int) -> bool:
	var typed: Array = LeagueTextField.type_char(query, char(unicode)) if unicode > 0 \
		else LeagueTextField.type_name(query, code)
	if not bool(typed[0]):
		return false
	query = str(typed[1]).to_lower()
	picker_open = false
	picker_mark = ""
	return true


static func sheet_of(screen: Object) -> LeagueSetupSheet:
	var sheets = screen.get("sheets")
	if sheets == null:
		return null
	return sheets.get("setup") as LeagueSetupSheet


static func confirm_of(screen: Object) -> LeagueSetupConfirm:
	var setup := sheet_of(screen)
	if setup == null:
		return null
	return setup.confirm


static func caption(view: Dictionary) -> String:
	var count := int(view.get("count", 0))
	return "%d SELECTED" % count if count > 0 else "OPTIONAL · SKIP FOR ALL CLUBS"


func layout(vp: Vector2, view: Dictionary) -> Array:
	confirm.sync()
	var touch := bool(view.get("touch", false))
	var items: Array = [{"id": "setup:back", "kind": "button", "label": "BACK", "pinned": true,
		"rect": LeagueExtra.back_rect(touch)}]
	var count := int(view.get("count", 0))
	var primary_id: String = "setup:start" if count > 0 else "setup:skip"
	var primary_label: String = "START SEASON" if count > 0 else "SKIP"
	items.append({"id": primary_id, "kind": "button", "label": primary_label, "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 170.0, touch)})
	var wide: bool = vp.x >= 960.0
	if wide:
		var left_w: float = minf(540.0, maxf(vp.x * 0.4, 380.0))
		_left(items, Rect2(24.0, HEADER + 12.0, left_w, vp.y), view, touch)
		_right(items, Rect2(24.0 + left_w + 20.0, HEADER + 12.0,
			vp.x - left_w - 68.0, vp.y), view, touch, vp)
		return items
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var tab_w: float = (vp.x - 48.0 - CHIP_GAP) * 0.5
	var picked := str(view.get("tab", "pick")) == "pick"
	items.append({"id": "setup:tab:pick", "kind": "chip", "label": "PICK CLUBS",
		"rect": Rect2(24.0, HEADER + 8.0, tab_w, chip_h)})
	items.append({"id": "setup:tab:selected", "kind": "chip",
		"label": "SELECTED (%d)" % count,
		"rect": Rect2(24.0 + tab_w + CHIP_GAP, HEADER + 8.0, tab_w, chip_h)})
	var top := HEADER + chip_h + 16.0
	var box := Rect2(24.0, top, vp.x - 48.0, vp.y)
	if picked:
		_right(items, box, view, touch, vp)
	else:
		_left(items, box, view, touch)
	return items


func _left(items: Array, box: Rect2, view: Dictionary, touch: bool) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	var clubs: Array = view.get("clubs", [])
	if clubs.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "No teams selected yet. Pick clubs on the right or press SKIP.",
			"rect": Rect2(x, y, w, 24.0)})
		return
	var auto_h: float = UiChrome.tap_h(AUTO_H, touch)
	items.append({"id": "setup:auto", "kind": "tick", "label": "AUTO ADVANCE",
		"sub": "SKIP TO FOLLOWED CLUBS", "checked": bool(view.get("auto", false)),
		"rect": Rect2(x, y, w, auto_h)})
	y += auto_h + 10.0
	items.append({"id": "", "kind": "caption", "label": "YOUR CLUBS",
		"rect": Rect2(x, y, w, 20.0)})
	y += 24.0
	var row_h: float = 48.0 if touch else ROW_H + 6.0
	var open := str(view.get("alerts", ""))
	for club in clubs:
		var cid := str(club["id"])
		items.append({"id": EntityLabel.club_door(cid), "kind": "club", "club": club,
			"rect": Rect2(x, y, w, row_h)})
		var rem: float = UiChrome.tap_h(ROW_H - 8.0, touch)
		items.append({"id": "setup:remove:" + cid, "kind": "remove",
			"rect": Rect2(x + w - REMOVE_W, y + (row_h - rem) * 0.5, REMOVE_W, rem)})
		var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
		items.append({"id": "setup:alerts:" + cid, "kind": "chip",
			"label": "ALERTS ▴" if open == cid else "ALERTS ▾",
			"rect": Rect2(x + w - REMOVE_W - ALERT_W - 8.0, y + (row_h - chip_h) * 0.5,
				ALERT_W, chip_h)})
		y += row_h + GAP
		if open != cid:
			continue
		var mask := int(view.get("mask", 0))
		for category in view.get("categories", []):
			var bit := int(category["bit"])
			var tick_h: float = UiChrome.tap_h(TICK_H, touch)
			items.append({"id": "setup:alert:%s:%s" % [cid, str(category["id"])], "kind": "tick",
				"label": str(category["label"]), "checked": LeagueInterestAlerts.has(mask, bit),
				"rect": Rect2(x, y, w, tick_h)})
			y += tick_h + 4.0
		var reset_h: float = UiChrome.tap_h(CHIP_H, touch)
		items.append({"id": "setup:alertreset:" + cid, "kind": "chip",
			"label": "RESET DEFAULTS", "rect": Rect2(x, y, 180.0, reset_h)})
		y += reset_h + GAP


func _right(items: Array, box: Rect2, view: Dictionary, touch: bool, vp: Vector2) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	items.append({"id": "setup:search", "kind": "field", "value": str(view.get("query", "")),
		"placeholder": "QUICK SEARCH", "rect": Rect2(x, y, w, UiChrome.tap_h(FIELD_H, touch))})
	y += UiChrome.tap_h(FIELD_H, touch) + 10.0
	if str(view.get("query", "")) == "":
		y = _picker(items, view, x, y, w, touch, vp)
	items.append({"id": "", "kind": "caption", "label": "CLUBS", "rect": Rect2(x, y, w, 20.0)})
	y += 24.0
	var row_h: float = 48.0 if touch else ROW_H + 4.0
	for pick in view.get("picks", []):
		var cid := str(pick["id"])
		var door: String = ("setup:remove:" if bool(pick.get("followed", false)) else "setup:add:") + cid
		items.append({"id": door, "kind": "result", "club": pick,
			"rect": Rect2(x, y, w, row_h)})
		if bool(pick.get("followed", false)):
			var mark_h: float = UiChrome.tap_h(24.0, touch)
			items.append({"id": "", "kind": "chip", "label": "FOLLOWING",
				"rect": Rect2(x + w - 96.0, y + (row_h - mark_h) * 0.5, 88.0, mark_h)})
		y += row_h + GAP


func _picker(items: Array, view: Dictionary, x: float, y: float, w: float,
		touch: bool, vp: Vector2) -> float:
	var leagues: Array = view.get("leagues", [])
	if leagues.is_empty():
		return y
	var selected := str(view.get("league", ""))
	var entry: Dictionary = {}
	for raw in leagues:
		var row: Dictionary = raw
		if str(row.get("id", "")) == selected:
			entry = row
			break
	if entry.is_empty():
		entry = leagues[0] as Dictionary
	var label := "%s · %s" % [str(entry.get("nation", "")), str(entry.get("label", ""))]
	var picker_h: float = UiChrome.tap_h(FloorSelect.HEIGHT, touch)
	var anchor := Rect2(x, y, w, picker_h)
	var open := bool(view.get("picker_open", false)) and leagues.size() > 1
	items.append({"id": "setup:picker", "kind": "floor", "label": label,
		"flag": entry.get("flag", null), "disabled": leagues.size() <= 1,
		"open": open, "rect": anchor})
	if not open:
		return y + picker_h + PICKER_GAP
	var entries: Array = []
	var chosen := -1
	var marked := -1
	var mark_id := str(view.get("picker_mark", ""))
	for raw in view.get("nations", []):
		var group: Dictionary = raw
		entries.append({"label": str(group.get("nation", "")), "heading": true,
			"flag": group.get("flag", null)})
		for lg_raw in group.get("leagues", []):
			var lg: Dictionary = lg_raw
			var lid := str(lg.get("id", ""))
			entries.append({"label": str(lg.get("label", "")), "id": lid, "indent": 14.0})
			if lid == selected:
				chosen = entries.size() - 1
			if mark_id != "" and lid == mark_id:
				marked = entries.size() - 1
	if chosen < 0:
		chosen = 0
	if marked < 0:
		marked = chosen
	var cap := PICKER_CAP_TOUCH if touch else PICKER_CAP
	var rows := FloorListMetrics.cap_below(anchor, vp, vp.y, entries.size(), touch, cap)
	var rect := FloorListMetrics.place_below(anchor, vp, vp.y, entries.size(), touch, cap, rows)
	items.append({"id": "setup:list", "kind": "floor_list", "entries": entries,
		"chosen": chosen, "marked": marked, "visible_cap": rows, "touch": touch,
		"rect": rect})
	return y + picker_h + PICKER_GAP


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, false)

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var right: float = LeagueExtra.primary_rect(vp, 170.0,
		bool(view.get("touch", false))).size.x + 12.0
	LeagueExtra.header(c, vp, fonts, "SET UP TEAMS OF INTEREST", caption(view), right, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
