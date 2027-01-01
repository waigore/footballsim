class_name LeagueNetworksSheet
extends LeagueBoardSheet


const LINK_H := 58.0
const LINK_H_NARROW := 88.0
const CHIP_H := 30.0
const CHIP_GAP := 4.0
const WIDE_CHIPS := 4
const NARROW_CHIPS := 2
const WIDE_MIN := 720.0
const MIN_HIT_W := 28.0

const EMPTY_LINKS := "No active club links yet. Clubs form affiliations and scouting pacts on their own at season rollover."
const EMPTY_AFFILIATIONS := "No strategic affiliations yet."
const EMPTY_MULTI := "No multi-club groups in this save."
const EMPTY_PACT := "No scouting pacts yet."
const EMPTY_MOVES := "No pipeline moves between linked clubs yet."
const EMPTY_CORRIDORS := "No cross-border moves this season yet."


func _chrome_title(_view: Dictionary) -> String:
	return "CLUB NETWORKS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	_filters(items, lane, vp, view, touch)
	_links(items, lane, vp, view, touch)
	_moves(items, lane, view)
	_corridors(items, lane, view)


func _filters(items: Array, lane: SheetLane, vp: Vector2, view: Dictionary,
		touch: bool) -> void:
	var chips: Array = view.get("chips", [])
	var usable := ResponsiveGrid.usable_width(vp)
	var cols: int = WIDE_CHIPS if usable >= WIDE_MIN else NARROW_CHIPS
	var cell_w := ResponsiveGrid.cell_width(usable, cols, ResponsiveGrid.GUTTER)
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var top := lane.y
	for i in range(chips.size()):
		var chip: Dictionary = chips[i]
		var col: int = i % cols
		var row_index := int(float(i) / float(cols))
		var x: float = ResponsiveGrid.cell_x(col, cols, cell_w, ResponsiveGrid.GUTTER)
		items.append({"id": str(chip.get("id", "")), "kind": "button",
			"label": str(chip.get("label", "")),
			"primary": bool(chip.get("selected", false)),
			"rect": Rect2(x, top + float(row_index) * (chip_h + CHIP_GAP), cell_w, chip_h)})
	var rows: int = int(ceil(float(chips.size()) / float(cols)))
	lane.y = top + float(rows) * (chip_h + CHIP_GAP) + ChromeRhythm.CLEAR


func _links(items: Array, lane: SheetLane, vp: Vector2, view: Dictionary,
		touch: bool) -> void:
	lane.caption(items, "LINKS")
	var links: Array = view.get("links", [])
	if links.is_empty():
		lane.note(items, _empty_links(str(view.get("filter", "all"))), 22.0, 6.0)
		return
	var grid := ResponsiveGrid.layout(vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var index := 0
	while index < links.size():
		var row_links: Array = []
		for col in range(cols):
			if index + col < links.size():
				row_links.append(links[index + col])
		var wrap_row := cols == 1
		if not wrap_row:
			for raw in row_links:
				if _needs_wrap(raw, cell_w):
					wrap_row = true
					break
		var link_h := _link_height(wrap_row, touch)
		for col in range(row_links.size()):
			var link: Dictionary = row_links[col]
			var box := Rect2(float(xs[col]), y, cell_w, link_h)
			items.append({"id": "", "kind": "link_row", "row": link, "narrow": wrap_row,
				"rect": box})
			_club_hits(items, box, link, touch)
		y += link_h + lane.gap
		index += cols
	lane.y = y
	LeagueMarketPager.band(items, lane, view.get("page", {}), "tpage:networks", touch)


static func _needs_wrap(link: Dictionary, cell_w: float) -> bool:
	var sub_font: Font = UiTypography.font(&"caption")
	var kind_w := ChromeRhythm.width(sub_font, str(link.get("kind_label", "")), &"caption")
	var terms_w := ChromeRhythm.width(sub_font, str(link.get("terms", "")), &"caption")
	var room := cell_w - ChromeRhythm.INSET_X * 2.0 - ChromeRhythm.CLEAR * 2.0
	return kind_w + terms_w > room


static func _link_height(narrow: bool, touch: bool) -> float:
	var main_box: float = ChromeRhythm.box_h(UiTypography.font(&"meta"), &"meta")
	var sub_box: float = ChromeRhythm.box_h(UiTypography.font(&"caption"), &"caption")
	var lines: float = 2.0 if narrow else 1.0
	var span: float = main_box + ChromeRhythm.CLEAR + sub_box * lines
	var floor_h: float = LINK_H_NARROW if narrow else LINK_H
	return UiChrome.tap_h(maxf(floor_h, span + ChromeRhythm.INSET_Y * 2.0 + 2.0), touch)


func _club_hits(items: Array, box: Rect2, link: Dictionary, touch: bool) -> void:
	var parent_id := str(link.get("parent_id", ""))
	var feeder_id := str(link.get("feeder_id", ""))
	var label_font: Font = UiTypography.font(&"meta")
	var parent_text := str(link.get("parent_name", "")).to_upper()
	var feeder_text := str(link.get("feeder_name", "")).to_upper()
	var arrow := " → "
	var x0 := box.position.x + ChromeRhythm.INSET_X
	var parent_w := ChromeRhythm.width(label_font, parent_text, &"meta")
	var arrow_w := ChromeRhythm.width(label_font, arrow, &"meta")
	var feeder_x := x0 + parent_w + arrow_w
	var right_edge := box.position.x + box.size.x - ChromeRhythm.INSET_X
	var hit_h := 44.0 if touch else maxf(box.size.y - 8.0, 1.0)
	var y := box.position.y + 2.0
	if parent_id != "":
		var width := minf(maxf(parent_w, MIN_HIT_W), maxf(right_edge - x0, 1.0))
		if feeder_id != "":
			width = minf(width, maxf(feeder_x - x0, 1.0))
		items.append({"id": "club:" + parent_id, "kind": "",
			"rect": Rect2(x0, y, width, hit_h)})
	if feeder_id != "":
		var start_x := minf(feeder_x, maxf(right_edge - 1.0, x0))
		var width := minf(maxf(ChromeRhythm.width(label_font, feeder_text, &"meta"), MIN_HIT_W),
			maxf(right_edge - start_x, 1.0))
		items.append({"id": "club:" + feeder_id, "kind": "",
			"rect": Rect2(start_x, y, width, hit_h)})


func _moves(items: Array, lane: SheetLane, view: Dictionary) -> void:
	lane.caption(items, "RECENT PIPELINE MOVES")
	var moves: Array = view.get("moves", [])
	if moves.is_empty():
		lane.note(items, EMPTY_MOVES)
		return
	for raw in moves:
		var move: Dictionary = raw
		var player_id := str(move.get("player_id", ""))
		var headline := "%s · %s → %s" % [str(move.get("player_name", "")).to_upper(),
			str(move.get("from_name", "")).to_upper(), str(move.get("to_name", "")).to_upper()]
		lane.row(items, {"id": "player:" + player_id if player_id != "" else "",
			"kind": "market_row", "row": {"headline": headline},
			"right": _move_right(move)}, lane.row_h)
	lane.skip(4.0)


func _move_right(move: Dictionary) -> String:
	if str(move.get("kind", "")) == MarketDeals.LOAN:
		return "LOAN"
	var text := MarketCurrency.format(int(move.get("fee", 0)))
	var sell_on := float(move.get("sell_on", 0.0))
	if sell_on > 0.0:
		text += " + %d%%" % int(round(sell_on * 100.0))
	return text


func _corridors(items: Array, lane: SheetLane, view: Dictionary) -> void:
	lane.caption(items, "TOP CORRIDORS")
	var corridors: Array = view.get("corridors", [])
	if corridors.is_empty():
		lane.note(items, EMPTY_CORRIDORS)
		return
	for raw in corridors.slice(0, LeagueNetworksView.CORRIDOR_LIMIT):
		var row: Dictionary = raw
		lane.row(items, {"id": "", "kind": "market_row",
			"row": {"headline": "%s → %s" % [str(row.get("from_country", "")),
				str(row.get("to_country", ""))]},
			"right": "%d DEALS · %s" % [int(row.get("deals", 0)),
				MarketCurrency.format(int(row.get("fee", 0)))]}, lane.row_h)


static func _empty_links(filter: String) -> String:
	match filter:
		"affiliations":
			return EMPTY_AFFILIATIONS
		"multi_club":
			return EMPTY_MULTI
		"pact":
			return EMPTY_PACT
	return EMPTY_LINKS
