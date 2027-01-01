class_name LeagueInterestNewsSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const CHIP_H := 30.0
const CHIP_GAP := 8.0
const CHIP_TOP := 8.0
const CARD_H := 96.0
const CARD_TOUCH_H := 104.0


var hints := DateHints.new()

var names := InterestNames.new()

var strip := InterestBoard.new()


static func caption(view: Dictionary) -> String:
	var date := str(view.get("date", ""))
	var fresh := int(view.get("new_count", 0))
	var day := LeagueInterestNewsCopy.header_day(date)
	if fresh > 0:
		return "%s · %d NEW" % [day, fresh]
	return "%s · %d ITEMS" % [day, int(
		(view.get("counts", {}) as Dictionary).get("all", 0))]


static func empty_note(view: Dictionary) -> String:
	if str(view.get("filter", "")) != "" or str(view.get("club", "")) != "":
		return "No news matches these filters."
	return "No news for your teams yet."


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = [LeagueExtra.back_item(touch)]
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	var y := HEADER + CHIP_TOP
	var filter := str(view.get("filter", ""))
	var counts: Dictionary = view.get("counts", {})
	var wanted: Array = view.get("groups", [])
	var chip_w: float = minf(150.0, (vp.x - 48.0 - CHIP_GAP * float(wanted.size() - 1))
		/ maxf(float(wanted.size()), 1.0))
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var x := 24.0
	for group in wanted:
		var gid := str(group["id"])
		var base := "" if gid == "all" else gid
		var label := "%s %d" % [str(group["label"]), int(counts.get(gid, 0))]
		items.append({"id": "inews:filter:" + gid, "kind": "chip", "label": label,
			"rect": Rect2(x, y, chip_w, chip_h)})
		x += chip_w + CHIP_GAP
	y += chip_h + 8.0
	var clubs: Array = view.get("clubs", [])
	if clubs.size() >= 2:
		var club := str(view.get("club", ""))
		var all_label := "ALL CLUBS"
		var club_w: float = minf(160.0, (vp.x - 48.0 - CHIP_GAP * 3.0) / 4.0)
		var cx := 24.0
		var rows_count := int(ceil(float(clubs.size() + 1) / 4.0))
		var row := 0
		var placed := 0
		var labels: Array = [{"id": "", "label": all_label}]
		for entry in clubs:
			labels.append({"id": str(entry["id"]), "label": str(entry["abbr"])})
		for entry in labels:
			if placed >= 4:
				placed = 0
				row += 1
				cx = 24.0
			var selected := str(entry["id"]) == club
			items.append({"id": "inews:club:" + str(entry["id"]), "kind": "chip",
				"label": str(entry["label"]), "selected": selected,
				"rect": Rect2(cx, y + float(row) * (chip_h + 8.0), club_w, chip_h)})
			cx += club_w + CHIP_GAP
			placed += 1
		y += float(rows_count) * (chip_h + 8.0)
	var events: Array = view.get("events", [])
	if events.is_empty():
		items.append({"id": "", "kind": "note", "label": empty_note(view),
			"rect": Rect2(24.0, y, vp.x - 48.0, InterestBoard.note_h())})
		return items
	var flat_h := InterestNewsGeometry.flat_height(CARD_H)
	var card_h: float = maxf(CARD_TOUCH_H, flat_h) if touch else flat_h
	var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS,
		ResponsiveGrid.GUTTER)
	var cols := int(grid["cols"])
	var card_w := float(grid["cell_w"])
	var xs: Array = grid["xs"]
	var gutter := float(grid["gutter"])
	var top := y
	var col := 0
	var row_h := 0.0
	for event in events:
		var card_h_event: float = card_h
		if bool((event as Dictionary).get("saga", false)):
			card_h_event = InterestNewsGeometry.measure_saga(event as Dictionary, card_w)
		var card_x: float = float(xs[col])
		var door := str((event as Dictionary).get("door", ""))
		if door == "":
			door = EntityLabel.club_door(str((event as Dictionary).get("club_id", "")))
		items.append({"id": door, "kind": "interest_card", "event": event,
			"rect": Rect2(card_x, top, card_w, card_h_event)})
		row_h = maxf(row_h, card_h_event)
		col += 1
		if col >= cols:
			col = 0
			top += row_h + gutter
			row_h = 0.0
	if col > 0:
		top += row_h + gutter
	return items


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, false)


func interest_news_layer() -> Control:
	return strip

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var right: float = LeagueExtra.primary_rect(vp, 140.0,
		bool(view.get("touch", false))).size.x + 12.0
	LeagueExtra.header(c, vp, fonts, "TOI NEWS", caption(view), right, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
