class_name LeagueCupsSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER

const CARD_H := 84.0
const NOTE_TOP := 22.0

const DRAW_W := 150.0
const CHIP_H := 28.0
const CHIP_GAP := 6.0
const FILTER_IDS := ["all", "full", "fast"]

var hints := DateHints.new()

var names := InterestNames.new()

var strip := CupList.new()

var detail_filter := "all"


static func caption(view: Dictionary) -> String:
	var cups: Array = view.get("cups", [])
	var settled := 0
	for cup in cups:
		if bool((cup as Dictionary).get("complete", false)):
			settled += 1
	return "%d CUPS · %d SETTLED" % [cups.size(), settled]


static func card_lines(cup: Dictionary) -> Array:
	var stage := str(cup.get("stage_name", ""))
	var date := str(cup.get("next_date", ""))
	var line := ""
	if bool(cup.get("complete", false)):
		line = "WINNER  %s" % str(cup.get("winner", ""))
	elif date != "":
		line = "NEXT  %s  ·  %d CLUBS IN" % [FixtureCalendar.day_label(date), int(cup.get("clubs", 0))]
	else:
		line = "%d CLUBS IN" % int(cup.get("clubs", 0))
	return [stage if stage != "" else "NOT DRAWN", line]


static func empty_note(view: Dictionary) -> String:
	if (view.get("cups", []) as Array).is_empty():
		return "This save runs no domestic cups."
	return ""


static func body_top() -> float:
	var ink_bottom := HEADER + 10.0 + ChromeRhythm.descent(UiTheme.bold(), &"caption")
	return ink_bottom + 6.0


func cups_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var y := HEADER + NOTE_TOP
	var w := vp.x - 48.0
	var card_h: float = UiChrome.tap_h(CupCard.card_height(CARD_H), touch)
	var grid := ResponsiveGrid.layout(vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var gutter := float(grid["gutter"])
	var winners: Array = []
	for cup in view.get("cups", []):
		var wid := str((cup as Dictionary).get("winner_id", ""))
		if wid != "":
			winners.append(wid)
	for raw in view.get("preseason", []):
		var wid := str((raw as Dictionary).get("winner_id", ""))
		if wid != "":
			winners.append(wid)
	if not winners.is_empty():
		PLRepository.shared().club_countries_by_ids(winners)
	var note := empty_note(view)
	if note != "":
		items.append({"id": "", "kind": "note", "label": note,
			"rect": Rect2(24.0, y, w, 24.0)})
		y += 30.0
	var gate := _detail_rows(items, view, vp, y, touch)
	var cups: Array = gate["cups"]
	y = float(gate["y"])
	for start in range(0, cups.size(), cols):
		var top := y
		for offset in range(cols):
			var index := start + offset
			if index >= cups.size():
				break
			var row: Dictionary = cups[index]
			var rect := Rect2(float(xs[offset]), top, cell_w, card_h)
			var winner_id := str(row.get("winner_id", ""))
			items.append({"id": "cup:" + str(row["id"]), "kind": "cup_card", "cup": row,
				"club": EntityLabel.club(winner_id, str(row.get("winner", ""))), "rect": rect})
			if bool(row.get("pending_draw", false)):
				var chip_w: float = minf(DRAW_W, cell_w * 0.34)
				var chip_h: float = UiChrome.tap_h(24.0, touch)
				items.append({"id": "cupdraw:" + str(row["id"]), "kind": "chip",
					"label": "REVEAL DRAW",
					"rect": Rect2(rect.end.x - chip_w - 10.0, rect.end.y - chip_h - 6.0,
						chip_w, chip_h)})
		y = top + card_h + gutter
	var preseason: Array = view.get("preseason", [])
	if not preseason.is_empty():
		y += 6.0
		items.append({"id": "", "kind": "caption", "label": "PRE-SEASON",
			"rect": Rect2(24.0, y, w, 18.0)})
		y += 24.0
		for start in range(0, preseason.size(), cols):
			var top := y
			for offset in range(cols):
				var index := start + offset
				if index >= preseason.size():
					break
				var row: Dictionary = preseason[index]
				var rect := Rect2(float(xs[offset]), top, cell_w, card_h)
				var winner_id := str(row.get("winner_id", ""))
				items.append({"id": LeagueCompDoors.PREFIX + str(row["id"]),
					"kind": "cup_card", "cup": row,
					"club": EntityLabel.club(winner_id, str(row.get("winner", ""))),
					"rect": rect})
			y = top + card_h + gutter
	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	return items


func _detail_rows(items: Array, view: Dictionary, vp: Vector2, y: float,
		touch: bool) -> Dictionary:
	var all_cups: Array = view.get("cups", [])
	var full_n := 0
	var fast_n := 0
	for raw_cup in all_cups:
		if str((raw_cup as Dictionary).get("detail", "full")) == "fast":
			fast_n += 1
		else:
			full_n += 1
	if full_n > 0 and fast_n > 0:
		y = _filter_chips(items, full_n, fast_n, y, touch)
	var cups: Array = _filtered(all_cups)
	if cups.is_empty():
		cups = all_cups
	var any_fast := false
	for raw_cup in cups:
		if str((raw_cup as Dictionary).get("detail", "full")) == "fast":
			any_fast = true
			break
	if any_fast:
		items.append({"id": "", "kind": "note",
			"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
				UiTheme.medium(), 10, vp.x - 48.0),
			"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
		y += 26.0
	return {"cups": cups, "y": y}


func _filter_chips(items: Array, full_n: int, fast_n: int, y: float, touch: bool) -> float:
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var x := 24.0
	for fid in FILTER_IDS:
		var text := "ALL"
		if fid == "full":
			text = "FULL (%d)" % full_n
		elif fid == "fast":
			text = "FAST (%d)" % fast_n
		var chosen: bool = detail_filter == fid
		var label: String = ("• " if chosen else "") + text
		var w: float = maxf(ChromeRhythm.width(UiTheme.bold(), label, ChipPill.READ_SIZE)
			+ 18.0, 60.0)
		items.append({"id": "cups:filter:" + fid, "kind": "chip", "label": label,
			"selected": chosen, "rect": Rect2(x, y, w, chip_h)})
		x += w + CHIP_GAP
	return y + chip_h + 8.0


func _filtered(cups: Array) -> Array:
	var out: Array = []
	for raw in cups:
		var detail := str((raw as Dictionary).get("detail", "full"))
		if detail_filter == "full" and detail == "fast":
			continue
		if detail_filter == "fast" and detail != "fast":
			continue
		out.append(raw)
	return out

# gd-tools: no cover start

func draw_cups_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var bold: Font = fonts["bold"]
	var right: float = LeagueExtra.primary_rect(vp, 140.0, bool(view.get("touch", false))).size.x + 12.0
	LeagueExtra.header(c, vp, fonts, "DOMESTIC CUPS", caption(view), right, true,
		bool(view.get("touch", false)))
	UiChrome.text(c, Vector2(24.0, HEADER + 10.0), "EVERY CUP SETTLES ON THE SEASON CLOCK", &"caption",
		UiChrome.C_DIM, bold)
	hints_out.add(Rect2(24.0, HEADER + 2.0, 260.0, 12.0), "cups")


# gd-tools: no cover end
