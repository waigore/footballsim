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
const MODE := "setup"
const ROW_RESERVE := 198.0
const AGENCY := "Following a club in a Fast league runs its matches in Full detail."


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


static func chip_height(touch: bool, base_h: float = CHIP_H) -> float:
	var role := ChipPill.SIZE
	var pitch := ChromeRhythm.pitch(base_h, UiTypography.font(role), role, 6.0)
	return UiChrome.tap_h(pitch, touch)


static func remove_height(touch: bool) -> float:
	var role := InterestRows.REMOVE_SIZE
	var pitch := ChromeRhythm.pitch(ROW_H - 8.0, UiTypography.font(role), role, 6.0)
	return UiChrome.tap_h(pitch, touch)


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
	var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2, ResponsiveGrid.GUTTER)
	var usable := float(split["usable_w"])
	var gutter := float(split["gutter"])
	var note_h: float = InterestBoard.note_h()
	items.append({"id": "", "kind": "note",
		"label": LeagueColumns.fit_name(AGENCY, UiTypography.font(InterestBoard.NOTE_SIZE), InterestBoard.NOTE_SIZE, usable),
		"rect": Rect2(ResponsiveGrid.MARGIN, HEADER + 2.0, usable, note_h)})
	var content_top: float = HEADER + note_h + 12.0
	if int(split["cols"]) >= 2:
		var left_w := clampf(usable * 0.4, 360.0, 540.0)
		var right_w := maxf(usable - left_w - gutter, 1.0)
		_left(items, Rect2(ResponsiveGrid.MARGIN, content_top, left_w, vp.y), view, touch)
		_right(items, Rect2(ResponsiveGrid.MARGIN + left_w + gutter, content_top,
			right_w, vp.y), view, touch, vp)
		return items
	var chip_h: float = chip_height(touch)
	var tab_w: float = (usable - CHIP_GAP) * 0.5
	var picked := str(view.get("tab", "pick")) == "pick"
	items.append({"id": "setup:tab:pick", "kind": "chip", "label": "PICK CLUBS",
		"rect": Rect2(ResponsiveGrid.MARGIN, content_top, tab_w, chip_h)})
	items.append({"id": "setup:tab:selected", "kind": "chip",
		"label": "SELECTED (%d)" % count,
		"rect": Rect2(ResponsiveGrid.MARGIN + tab_w + CHIP_GAP, content_top, tab_w, chip_h)})
	var top := content_top + chip_h + 10.0
	var box := Rect2(ResponsiveGrid.MARGIN, top, usable, vp.y)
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
			"label": "No teams selected yet.",
			"rect": Rect2(x, y, w, InterestBoard.note_h())})
		return
	var auto_h: float = UiChrome.tap_h(AUTO_H, touch)
	items.append({"id": "setup:auto", "kind": "tick", "label": "AUTO ADVANCE",
		"sub": "SKIP TO FOLLOWED CLUBS", "checked": bool(view.get("auto", false)),
		"rect": Rect2(x, y, w, auto_h)})
	y += auto_h + 10.0
	var caption_h: float = InterestBoard.caption_h()
	items.append({"id": "", "kind": "caption", "label": "YOUR CLUBS",
		"rect": Rect2(x, y, w, caption_h)})
	y += caption_h + InterestBoard.BAND_GAP
	var row_h: float = UiChrome.tap_h(
		InterestRows.club_height(48.0 if touch else ROW_H + 6.0), touch)
	var open := str(view.get("alerts", ""))
	var gutter := ResponsiveGrid.GUTTER
	var pane_cols := ResponsiveGrid.columns(w, ResponsiveGrid.MIN_COL_W,
		ResponsiveGrid.MAX_COLS, gutter)
	var cell_w := ResponsiveGrid.cell_width(w, pane_cols, gutter)
	var col := 0
	var row_top := y
	var row_open := ""
	for i in range(clubs.size()):
		var club: Dictionary = clubs[i]
		if col == 0:
			row_top = y
			row_open = ""
		var cid := str(club["id"])
		var cell := Rect2(ResponsiveGrid.cell_x(col, pane_cols, cell_w, gutter, x),
			y, cell_w, row_h)
		items.append({"id": EntityLabel.club_door(cid), "kind": "club", "club": club,
			"right_reserve": ROW_RESERVE, "rect": cell})
		var rem: float = remove_height(touch)
		items.append({"id": "setup:remove:" + cid, "kind": "remove",
			"rect": Rect2(cell.end.x - REMOVE_W, cell.position.y + (row_h - rem) * 0.5,
				REMOVE_W, rem)})
		var chip_h: float = chip_height(touch)
		items.append({"id": "setup:alerts:" + cid, "kind": "chip",
			"label": "ALERTS ▴" if open == cid else "ALERTS ▾",
			"rect": Rect2(cell.end.x - REMOVE_W - ALERT_W - 8.0,
				cell.position.y + (row_h - chip_h) * 0.5, ALERT_W, chip_h)})
		if open == cid:
			row_open = cid
		col += 1
		if col >= pane_cols or i == clubs.size() - 1:
			y = row_top + row_h + GAP
			col = 0
			if row_open != "":
				y = _alerts_panel(items, row_open, x, y, w, touch, view)
				row_open = ""


func _right(items: Array, box: Rect2, view: Dictionary, touch: bool, vp: Vector2) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	items.append({"id": "setup:search", "kind": "field", "value": str(view.get("query", "")),
		"placeholder": "QUICK SEARCH", "rect": Rect2(x, y, w, UiChrome.tap_h(FIELD_H, touch))})
	y += UiChrome.tap_h(FIELD_H, touch) + 10.0
	var fold: float = StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp),
		UiTheme.medium(), bool(view.get("bar_shown", true)))
	if str(view.get("query", "")) == "":
		y = LeaguePicker.picker_panel(items, view, x, y, w, touch, vp, "setup:", fold)
	var caption_h: float = InterestBoard.caption_h()
	items.append({"id": "", "kind": "caption", "label": "CLUBS",
		"rect": Rect2(x, y, w, caption_h)})
	y += caption_h + InterestBoard.BAND_GAP
	var row_h: float = 48.0 if touch else ROW_H + 4.0
	var gutter := ResponsiveGrid.GUTTER
	var pane_cols := ResponsiveGrid.columns(w, ResponsiveGrid.MIN_COL_W,
		ResponsiveGrid.MAX_COLS, gutter)
	var cell_w := ResponsiveGrid.cell_width(w, pane_cols, gutter)
	var col := 0
	var row_top := y
	for pick in view.get("picks", []):
		var cid := str(pick["id"])
		if col == 0:
			row_top = y
		var cell := Rect2(ResponsiveGrid.cell_x(col, pane_cols, cell_w, gutter, x),
			y, cell_w, row_h)
		var door: String = ("setup:remove:" if bool(pick.get("followed", false)) else "setup:add:") + cid
		items.append({"id": door, "kind": "result", "club": pick, "rect": cell})
		if bool(pick.get("followed", false)):
			var mark_h: float = chip_height(touch, 24.0)
			items.append({"id": "", "kind": "chip", "label": "FOLLOWING",
				"rect": Rect2(cell.end.x - 96.0, cell.position.y + (row_h - mark_h) * 0.5,
					88.0, mark_h)})
		col += 1
		if col >= pane_cols:
			y = row_top + row_h + GAP
			col = 0
			row_top = y


func _alerts_panel(items: Array, cid: String, x: float, y: float, w: float, touch: bool,
		view: Dictionary) -> float:
	var mask := int(view.get("mask", 0))
	for category in view.get("categories", []):
		var bit := int(category["bit"])
		var tick_h: float = UiChrome.tap_h(TICK_H, touch)
		items.append({"id": "setup:alert:%s:%s" % [cid, str(category["id"])], "kind": "tick",
			"label": str(category["label"]), "checked": LeagueInterestAlerts.has(mask, bit),
			"rect": Rect2(x, y, w, tick_h)})
		y += tick_h + 4.0
	var reset_h: float = chip_height(touch)
	items.append({"id": "setup:alertreset:" + cid, "kind": "chip",
		"label": "RESET DEFAULTS", "rect": Rect2(x, y, 180.0, reset_h)})
	return y + reset_h + GAP


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, false)

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var right: float = LeagueExtra.primary_rect(vp, 170.0,
		bool(view.get("touch", false))).size.x + 12.0
	LeagueExtra.header(c, vp, fonts, "SET UP TEAMS OF INTEREST", caption(view), right, true,
		bool(view.get("touch", false)), false)

# gd-tools: no cover end
