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
const WIDE := 960.0
const NARROW := 520.0
const SWAP_W := 560.0


var hints := DateHints.new()

var names := InterestNames.new()

var strip := InterestBoard.new()

var customs: Array = []
var clubs: Array = []
var query := ""
var league := ""
var picked := ""
var tab := "customs"
var hidden := 0


func reset() -> void:
	query = ""
	league = ""
	picked = ""
	tab = "customs"
	hidden = 0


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
		"label": create_label(int(view.get("count", 0)), vp.x < NARROW),
		"rect": LeagueExtra.primary_rect(vp, PRIMARY_W, touch)})
	var y := _swaps(items, Rect2(24.0, HEADER + 8.0, vp.x - 48.0, 0.0), view, touch)
	if vp.x >= WIDE:
		var left_w: float = minf(520.0, maxf(vp.x * 0.4, 360.0))
		_left(items, Rect2(24.0, y, left_w, vp.y), view, touch)
		_right(items, Rect2(24.0 + left_w + 20.0, y, vp.x - left_w - 68.0, vp.y), view, touch)
		return items
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var tab_w: float = (vp.x - 48.0 - CHIP_GAP) * 0.5
	var mine := str(view.get("tab", "customs")) == "customs"
	items.append(chip("place:tab:customs",
		("• " if mine else "") + "CUSTOM CLUBS (%d)" % (view.get("customs", []) as Array).size(),
		Rect2(24.0, y, tab_w, chip_h)))
	items.append(chip("place:tab:league", ("" if mine else "• ") + "LEAGUE CLUBS",
		Rect2(24.0 + tab_w + CHIP_GAP, y, tab_w, chip_h)))
	var box := Rect2(24.0, y + chip_h + 10.0, vp.x - 48.0, vp.y)
	if mine:
		_left(items, box, view, touch)
	else:
		_right(items, box, view, touch)
	return items


func _swaps(items: Array, box: Rect2, view: Dictionary, touch: bool) -> float:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	var notice := str(view.get("notice", ""))
	if notice != "":
		items.append({"id": "", "kind": "note", "label": notice, "rect": Rect2(x, y, w, 22.0)})
		y += 24.0
	items.append({"id": "", "kind": "caption", "label": "ACTIVE SWAPS", "rect": Rect2(x, y, w, 20.0)})
	y += 24.0
	var swaps: Array = view.get("swaps", [])
	if swaps.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "No swaps yet. Select a custom club, then tap a league club to replace.",
			"rect": Rect2(x, y, w, 22.0)})
		return y + 30.0
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	for swap in swaps:
		items.append(chip("place:undo:" + str(swap["slot_id"]), "%s  ×" % str(swap["label"]),
			Rect2(x, y, minf(w, SWAP_W), chip_h)))
		y += chip_h + CHIP_GAP
	return y + 8.0


func _left(items: Array, box: Rect2, view: Dictionary, touch: bool) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	items.append({"id": "", "kind": "caption", "label": "YOUR CUSTOM CLUBS · TAP TO SELECT",
		"rect": Rect2(x, y, w, 20.0)})
	y += 24.0
	var hidden := int(view.get("hidden", 0))
	if hidden > 0:
		items.append({"id": "", "kind": "note",
			"label": "%d CLUB%s ALREADY IN A CUSTOM COMPETITION · HIDDEN" % [
				hidden, "" if hidden == 1 else "S"], "rect": Rect2(x, y, w, 22.0)})
		y += 24.0
	var row_h: float = 52.0 if touch else ROW_H + 10.0
	for club in view.get("customs", []):
		var row: Dictionary = club
		items.append({"id": "place:pick:" + str(row["id"]), "kind": "club", "club": row,
			"rect": Rect2(x, y, w, row_h)})
		if bool(row.get("picked", false)):
			_door_chip(items, "SELECTED", Rect2(x, y, w, row_h), touch)
		y += row_h + GAP


func _right(items: Array, box: Rect2, view: Dictionary, touch: bool) -> void:
	var x := box.position.x
	var w := box.size.x
	var y := box.position.y
	var field_h: float = UiChrome.tap_h(FIELD_H, touch)
	items.append({"id": "place:search", "kind": "field", "value": str(view.get("query", "")),
		"placeholder": "SEARCH CLUBS", "rect": Rect2(x, y, w, field_h)})
	y += field_h + 10.0
	if str(view.get("query", "")) == "":
		y = _chips(items, view.get("leagues", []), str(view.get("league", "")), x, y, w, touch)
	items.append({"id": "", "kind": "caption", "label": "ACTIVE LEAGUE CLUBS",
		"rect": Rect2(x, y, w, 20.0)})
	y += 24.0
	var row_h: float = 52.0 if touch else ROW_H + 10.0
	for pick in view.get("picks", []):
		var row: Dictionary = pick
		var swapped := bool(row.get("swapped", false))
		var door: String = "place:undo:" if swapped else "place:swap:"
		items.append({"id": door + str(row["slot_id"]), "kind": "club", "club": row,
			"rect": Rect2(x, y, w, row_h)})
		_door_chip(items, "UNDO  ×" if swapped else "SWAP", Rect2(x, y, w, row_h), touch)
		y += row_h + GAP


static func chip(id: String, label: String, rect: Rect2) -> Dictionary:
	return {"id": id, "kind": "chip", "label": label, "rect": rect,
		"text_size": ChromeDensity.read_size(ChipPill.READ_SIZE)}


func _door_chip(items: Array, label: String, row: Rect2, touch: bool) -> void:
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	items.append(chip("", label, Rect2(row.end.x - DOOR_W - 8.0,
		row.position.y + (row.size.y - chip_h) * 0.5, DOOR_W, chip_h)))


func _chips(items: Array, rows: Array, selected: String, x: float, y: float, w: float,
		touch: bool) -> float:
	if rows.is_empty():
		return y
	var per_row := 4
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var chip_w: float = (w - CHIP_GAP * float(per_row - 1)) / float(per_row)
	var col := 0
	var top := y
	for entry in rows:
		var id := str(entry.get("id", ""))
		var label := str(entry.get("label", id))
		items.append(chip("place:league:" + id, ("• " + label) if id == selected else label,
			Rect2(x + float(col) * (chip_w + CHIP_GAP), top, chip_w, chip_h)))
		col += 1
		if col >= per_row:
			col = 0
			top += chip_h + CHIP_GAP
	if col > 0:
		top += chip_h + CHIP_GAP
	return top + 2.0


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
		sub_label(int(view.get("count", 0))), right, true, touch)

# gd-tools: no cover end
