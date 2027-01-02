class_name LeaguePlaceSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H
const CHIP_H := 28.0
const CHIP_GAP := 6.0
const DOOR_W := 96.0
const PRIMARY_W := 200.0
const SKIP_W := 96.0
const NARROW := 520.0
const SWAP_W := 560.0
const FINANCE_W := 720.0
const ROW_RESERVE := 112.0
const GUIDANCE := "Custom clubs can only be placed in Full leagues. " \
	+ "Switch a league to Full Simulation in New League to place there."
const FINANCE_LABELS := {"cash": "Opening cash (£)", "revenue_base": "Revenue base (£)",
	"wage_budget": "Wage budget (£)", "reputation": "Reputation (1-99)"}


var hints := DateHints.new()

var names := InterestNames.new()

var strip := InterestBoard.new()

var customs: Array = []
var clubs: Array = []
var hidden_count := 0
var query := ""
var league := ""
var picker_open := false
var picker_mark := ""
var picked := ""
var tab := "customs"
var expanded := ""
var focus_override := ""


func reset() -> void:
	query = ""
	league = ""
	picker_open = false
	picker_mark = ""
	picked = ""
	tab = "customs"
	expanded = ""
	focus_override = ""


static func sheet_of(screen: Object) -> LeaguePlaceSheet:
	var sheets = screen.get("sheets")
	if sheets == null:
		return null
	return sheets.get("place") as LeaguePlaceSheet


static func create_label(count: int, compact: bool = false) -> String:
	var base: String = "CREATE" if compact else "CREATE SEASON"
	return "%s (%d)" % [base, count] if count > 0 else base


static func sub_label(count: int) -> String:
	if count <= 0:
		return "OPTIONAL · SKIP TO KEEP EVERY CLUB"
	return "%d SWAP%s · OPTIONAL" % [count, "" if count == 1 else "S"]


static func skip_rect(vp: Vector2, touch: bool) -> Rect2:
	var primary := LeagueExtra.primary_rect(vp, PRIMARY_W, touch)
	var w: float = UiChrome.tap_h(SKIP_W, touch)
	return Rect2(primary.position.x - w - 10.0, primary.position.y, w, primary.size.y)


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = [LeagueExtra.back_item(touch)]
	items.append({"id": "place:skip", "kind": "button", "label": "SKIP", "pinned": true,
		"rect": skip_rect(vp, touch)})
	items.append({"id": LeagueBusy.CREATE, "kind": "button", "primary": true, "pinned": true,
		"disabled": not bool(view.get("valid", true)),
		"label": create_label(int(view.get("count", 0)), vp.x < NARROW),
		"rect": LeagueExtra.primary_rect(vp, PRIMARY_W, touch)})
	var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2, ResponsiveGrid.GUTTER)
	var usable := float(split["usable_w"])
	var y := _swaps(items, Rect2(ResponsiveGrid.MARGIN, HEADER + 8.0, usable, 0.0),
		view, touch)
	if int(split["cols"]) >= 2:
		var left_w := clampf(usable * 0.4, 360.0, 540.0)
		var gutter := float(split["gutter"])
		var right_w := maxf(usable - left_w - gutter, 1.0)
		_left(items, Rect2(ResponsiveGrid.MARGIN, y, left_w, vp.y), view, touch)
		_right(items, Rect2(ResponsiveGrid.MARGIN + left_w + gutter, y, right_w, vp.y),
			view, touch, vp)
		return items
	var chip_h: float = UiChrome.tap_h(ChipPill.height(CHIP_H), touch)
	var tab_w: float = (usable - CHIP_GAP) * 0.5
	var mine := str(view.get("tab", "customs")) == "customs"
	items.append(chip("place:tab:customs",
		("• " if mine else "") + "CUSTOM CLUBS (%d)" % (view.get("customs", []) as Array).size(),
		Rect2(ResponsiveGrid.MARGIN, y, tab_w, chip_h)))
	items.append(chip("place:tab:league", ("" if mine else "• ") + "FULL LEAGUE CLUBS",
		Rect2(ResponsiveGrid.MARGIN + tab_w + CHIP_GAP, y, tab_w, chip_h)))
	var box := Rect2(ResponsiveGrid.MARGIN, y + chip_h + 10.0, usable, vp.y)
	if mine:
		_left(items, box, view, touch)
	else:
		_right(items, box, view, touch, vp)
	return items


func _swaps(items: Array, box: Rect2, view: Dictionary, touch: bool) -> float:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	var note_h: float = InterestBoard.note_h()
	var caption_h: float = InterestBoard.caption_h()
	for line in LeagueTableChrome.notice_lines(GUIDANCE, UiTheme.medium(), w):
		items.append({"id": "", "kind": "note", "label": str(line),
			"rect": Rect2(x, y, w, note_h)})
		y += note_h + InterestBoard.BAND_GAP
	var notice := str(view.get("notice", ""))
	if notice != "":
		items.append({"id": "", "kind": "note", "label": notice, "rect": Rect2(x, y, w, note_h)})
		y += note_h + InterestBoard.BAND_GAP
	items.append({"id": "", "kind": "caption", "label": "ACTIVE SWAPS",
		"rect": Rect2(x, y, w, caption_h)})
	y += caption_h + InterestBoard.BAND_GAP
	var swaps: Array = view.get("swaps", [])
	if swaps.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "No swaps yet. Choose a custom club, then the league club it replaces.",
			"rect": Rect2(x, y, w, note_h)})
		return y + note_h + InterestBoard.BAND_GAP
	var chip_h: float = UiChrome.tap_h(ChipPill.height(CHIP_H), touch)
	for raw in swaps:
		var swap: Dictionary = raw
		var slot := str(swap["slot_id"])
		var row_w := minf(w, SWAP_W)
		items.append({"id": "", "kind": "note",
			"label": "%s · %s" % [str(swap["label"]), str(swap["status"])],
			"rect": Rect2(x, y, w, note_h)})
		y += note_h + InterestBoard.BAND_GAP
		var fin_w := 116.0
		var undo_w := 104.0
		items.append(chip("place:fin:" + slot,
			"FINANCES ▴" if bool(swap["expanded"]) else "FINANCES ▾",
			Rect2(x, y, minf(fin_w, row_w), chip_h)))
		items.append(chip("place:undo:" + slot, "UNDO  ×",
			Rect2(x + minf(fin_w, row_w) + CHIP_GAP, y, minf(undo_w, row_w), chip_h)))
		y += chip_h + CHIP_GAP
		if bool(swap["expanded"]):
			y = _finances(items, swap, x, y, w, touch)
	return y + 8.0


func _finances(items: Array, swap: Dictionary, x: float, y: float, w: float,
		touch: bool) -> float:
	var inner_w := minf(w, FINANCE_W)
	var slot := str(swap["slot_id"])
	var cid := str(swap["competition_id"])
	var note_h: float = InterestBoard.note_h()
	var caption_h: float = InterestBoard.caption_h()
	items.append({"id": "", "kind": "caption",
		"label": "FINANCES IN %s (%d CLUBS) · LEAVE BLANK FOR LEAGUE DEFAULT" % [
			LeagueWizardCustom.competition_label(cid), int(swap["clubs"])],
		"rect": Rect2(x, y, inner_w, caption_h)})
	y += caption_h + InterestBoard.BAND_GAP
	var defaults: Dictionary = swap["defaults"]
	items.append({"id": "", "kind": "note",
		"label": "Defaults: Opening cash %s · Revenue %s · Wage %s · Rep %s" % [
			str(defaults["cash"]), str(defaults["revenue_base"]),
			str(defaults["wage_budget"]), str(defaults["reputation"])],
		"rect": Rect2(x, y, inner_w, note_h)})
	y += note_h + InterestBoard.BAND_GAP
	var field_h: float = UiChrome.tap_h(FIELD_H, touch)
	var over: Dictionary = swap["overrides"]
	var focus := str(swap.get("focus", ""))
	var side_labels := inner_w >= 520.0 and not touch
	for key in CustomClubSchema.FINANCE_KEYS:
		var raw: Variant = over.get(key)
		var value := "" if raw == null else str(int(raw))
		var label_text := "%s · Default: %s" % [str(FINANCE_LABELS[key]), str(defaults[key])]
		var field_x := x
		var field_w := inner_w
		if side_labels:
			items.append({"id": "", "kind": "caption", "label": label_text,
				"rect": Rect2(x, y + maxf((field_h - caption_h) * 0.5, 0.0), 220.0,
					caption_h)})
			field_x = x + 228.0
			field_w = maxf(inner_w - 228.0, 1.0)
		else:
			items.append({"id": "", "kind": "caption", "label": label_text,
				"rect": Rect2(x, y, inner_w, caption_h)})
			y += caption_h + InterestBoard.BAND_GAP
		items.append({"id": "place:ov:%s:%s" % [slot, str(key)], "kind": "field",
			"value": value, "placeholder": "Default: %s" % str(defaults[key]),
			"live": focus == str(key), "focused": focus == str(key),
			"rect": Rect2(field_x, y, field_w, field_h)})
		y += field_h + GAP
	for line in swap.get("errors", []):
		items.append({"id": "", "kind": "note", "tone": &"danger",
			"label": str(line), "rect": Rect2(x, y, inner_w, note_h)})
		y += note_h + InterestBoard.BAND_GAP
	var chip_h: float = UiChrome.tap_h(ChipPill.height(CHIP_H), touch)
	items.append(chip("place:reset:" + slot, "RESET TO DEFAULTS",
		Rect2(x, y, minf(200.0, inner_w), chip_h)))
	items.append(chip("place:done:" + slot, "DONE",
		Rect2(x + minf(206.0, inner_w), y, minf(96.0, inner_w), chip_h)))
	return y + chip_h + CHIP_GAP + 8.0


func _left(items: Array, box: Rect2, view: Dictionary, touch: bool) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	var caption_h: float = InterestBoard.caption_h()
	var note_h: float = InterestBoard.note_h()
	items.append({"id": "", "kind": "caption", "label": "YOUR CUSTOM CLUBS",
		"rect": Rect2(x, y, w, caption_h)})
	y += caption_h + InterestBoard.BAND_GAP
	var hidden_note := str(view.get("hidden_note", ""))
	if hidden_note != "":
		items.append({"id": "", "kind": "note", "label": hidden_note,
			"rect": Rect2(x, y, w, note_h)})
		y += note_h + InterestBoard.BAND_GAP
	var row_h: float = UiChrome.tap_h(
		InterestRows.club_height(52.0 if touch else ROW_H + 10.0), touch)
	var gutter := ResponsiveGrid.GUTTER
	var pane_cols := ResponsiveGrid.columns(w, ResponsiveGrid.MIN_COL_W,
		ResponsiveGrid.MAX_COLS, gutter)
	var cell_w := ResponsiveGrid.cell_width(w, pane_cols, gutter)
	var col := 0
	var row_top := y
	var tallest := 0.0
	for club in view.get("customs", []):
		var row: Dictionary = club
		if col == 0:
			row_top = y
		var box_cell := Rect2(ResponsiveGrid.cell_x(col, pane_cols, cell_w, gutter, x),
			y, cell_w, row_h)
		items.append({"id": "place:pick:" + str(row["id"]), "kind": "club", "club": row,
			"right_reserve": ROW_RESERVE, "rect": box_cell})
		if bool(row.get("picked", false)):
			_door_chip(items, "SELECTED", box_cell, touch)
		tallest = maxf(tallest, row_h)
		col += 1
		if col >= pane_cols:
			y = row_top + tallest + GAP
			col = 0
			tallest = 0.0
	if col > 0:
		y = row_top + tallest + GAP


func _right(items: Array, box: Rect2, view: Dictionary, touch: bool, vp: Vector2) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	var field_h: float = UiChrome.tap_h(FIELD_H, touch)
	items.append({"id": "place:search", "kind": "field", "value": str(view.get("query", "")),
		"placeholder": "SEARCH CLUBS", "rect": Rect2(x, y, w, field_h)})
	y += field_h + 10.0
	if str(view.get("query", "")) == "":
		y = LeaguePicker.picker_panel(items, view, x, y, w, touch, vp, "place:")
	var caption_h: float = InterestBoard.caption_h()
	items.append({"id": "", "kind": "caption", "label": "FULL LEAGUE CLUBS",
		"rect": Rect2(x, y, w, caption_h)})
	y += caption_h + InterestBoard.BAND_GAP
	var row_h: float = UiChrome.tap_h(
		InterestRows.club_height(52.0 if touch else ROW_H + 10.0), touch)
	var gutter := ResponsiveGrid.GUTTER
	var pane_cols := ResponsiveGrid.columns(w, ResponsiveGrid.MIN_COL_W,
		ResponsiveGrid.MAX_COLS, gutter)
	var cell_w := ResponsiveGrid.cell_width(w, pane_cols, gutter)
	var col := 0
	var row_top := y
	var tallest := 0.0
	for pick in view.get("picks", []):
		var row: Dictionary = pick
		if col == 0:
			row_top = y
		var box_cell := Rect2(ResponsiveGrid.cell_x(col, pane_cols, cell_w, gutter, x),
			y, cell_w, row_h)
		var swapped := bool(row.get("swapped", false))
		var door: String = "place:undo:" if swapped else "place:swap:"
		items.append({"id": door + str(row["slot_id"]), "kind": "club", "club": row,
			"right_reserve": ROW_RESERVE, "rect": box_cell})
		_door_chip(items, "UNDO  ×" if swapped else "SWAP", box_cell, touch)
		tallest = maxf(tallest, row_h)
		col += 1
		if col >= pane_cols:
			y = row_top + tallest + GAP
			col = 0
			tallest = 0.0
	if col > 0:
		y = row_top + tallest + GAP


static func chip(id: String, label: String, rect: Rect2) -> Dictionary:
	return {"id": id, "kind": "chip", "label": label, "rect": rect,
		"text_size": ChipPill.READ_SIZE}


func _door_chip(items: Array, label: String, row: Rect2, touch: bool) -> void:
	var chip_h: float = UiChrome.tap_h(ChipPill.height(CHIP_H), touch)
	items.append(chip("", label, Rect2(row.end.x - DOOR_W - 8.0,
		row.position.y + (row.size.y - chip_h) * 0.5, DOOR_W, chip_h)))


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, false)

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var right: float = LeagueExtra.primary_rect(vp, PRIMARY_W, touch).size.x \
		+ skip_rect(vp, touch).size.x + 22.0
	LeagueExtra.header(c, vp, fonts, "PLACE CUSTOM CLUBS",
		sub_label(int(view.get("count", 0))), right, true, touch, false)

# gd-tools: no cover end
