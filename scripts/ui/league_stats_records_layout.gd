class_name LeagueStatsRecordsLayout
extends RefCounted


const GRID_MIN_W := 460.0
const GRID_MAX_COLS := 2
const GRID_GUTTER := 12.0
const CARD_GAP := 12.0
const SECTION_GAP := 16.0
const CAPTION_H := 18.0
const CAPTION_AFTER := 8.0
const NOTE_AFTER := 10.0
const ROW_GAP := 4.0
const TRAILING_AIR := 24.0
const RECORD_BASE := 50.0
const RECORD_INSET := 4.0
const STREAK_BASE := 34.0
const RECORD_AIR := 3.0
const PAIR_MIN_W := 480.0


static func record_row_h(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.stack_pitch(RECORD_BASE, RECORD_INSET,
		UiTypography.font(StatsRecordRows.NAME_SIZE), StatsRecordRows.NAME_SIZE,
		StatsRecordRows.META_SIZE, RECORD_AIR), touch)


static func streak_row_h(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.pitch(STREAK_BASE,
		UiTypography.font(StatsRecordRows.NAME_SIZE), StatsRecordRows.NAME_SIZE, 8.0), touch)


static func layout(items: Array, vp: Vector2, top: float, view: Dictionary, touch: bool,
		names: InterestNames) -> float:
	var records: Dictionary = view.get("records", {})
	var y := LeagueStatsBar.compact(items, vp, top, view, LeagueStatsTabs.MATCHDAYS, touch)
	if not bool(records.get("available", true)):
		y = _note(items, 24.0, y, vp.x - 48.0, str(records.get("records_note", "")))
		items.append({"id": "", "kind": "", "rect": Rect2(24.0, y + TRAILING_AIR, 1.0, 0.0)})
		return y + TRAILING_AIR
	var grid := ResponsiveGrid.layout(vp, GRID_MIN_W, GRID_MAX_COLS, GRID_GUTTER)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var col_y: Array = []
	for i in range(cols):
		col_y.append(y)
	var last := 0.0
	for sid in ["biggest_wins", "highest_scoring", "streaks"]:
		var col := 0
		for c in range(1, cols):
			if float(col_y[c]) < float(col_y[col]) - 0.01:
				col = c
		var end_y := 0.0
		if sid == "biggest_wins":
			end_y = _matches_section(items, float(xs[col]), float(col_y[col]), cell_w,
				"BIGGEST WINS", records.get("biggest_wins", []), "margin",
				str(records.get("records_note", "")), touch)
		elif sid == "highest_scoring":
			end_y = _matches_section(items, float(xs[col]), float(col_y[col]), cell_w,
				"HIGHEST-SCORING MATCHES", records.get("highest_scoring", []), "goals",
				str(records.get("records_note", "")), touch)
		else:
			end_y = _streaks_section(items, float(xs[col]), float(col_y[col]), cell_w,
				records, touch, names)
		col_y[col] = end_y + SECTION_GAP
		last = maxf(last, end_y)
	items.append({"id": "", "kind": "", "rect": Rect2(24.0, last + TRAILING_AIR, 1.0, 0.0)})
	return last + TRAILING_AIR


static func _matches_section(items: Array, x: float, y: float, w: float, title: String,
		rows: Array, pill_kind: String, empty_note: String, touch: bool) -> float:
	y = _caption(items, x, y, w, title)
	if rows.is_empty():
		return _note(items, x, y, w, empty_note)
	var row_h := record_row_h(touch)
	for raw in rows:
		var row: Dictionary = raw
		var pill := ("+%d" % int(row.get("margin", 0))) if pill_kind == "margin" \
			else ("%dG" % int(row.get("total_goals", 0)))
		items.append({"id": "match:" + str(row.get("fixture_id", "")),
			"kind": "recordrow", "row": row, "pill": pill,
			"rect": Rect2(x, y, w, row_h)})
		y += row_h + ROW_GAP
	return y


static func _streaks_section(items: Array, x: float, y: float, w: float,
		records: Dictionary, touch: bool, names: InterestNames) -> float:
	y = _caption(items, x, y, w, "LONGEST SEASON STREAKS")
	var win: Array = records.get("longest_win", [])
	var unbeaten: Array = records.get("longest_unbeaten", [])
	var note := str(records.get("streaks_note", ""))
	if win.is_empty() and unbeaten.is_empty():
		return _note(items, x, y, w, note)
	if w >= PAIR_MIN_W:
		var card_w := (w - CARD_GAP) * 0.5
		var end_a := _streak_card(items, x, y, card_w, "LONGEST WIN STREAKS", win, "W",
			note, touch, names)
		var end_b := _streak_card(items, x + card_w + CARD_GAP, y, card_w,
			"LONGEST UNBEATEN STREAKS", unbeaten, "G", note, touch, names)
		return maxf(end_a, end_b)
	var end_c := _streak_card(items, x, y, w, "LONGEST WIN STREAKS", win, "W", note,
		touch, names)
	return _streak_card(items, x, end_c + 8.0, w, "LONGEST UNBEATEN STREAKS", unbeaten,
		"G", note, touch, names)


static func _streak_card(items: Array, x: float, y: float, w: float, title: String,
		rows: Array, suffix: String, empty_note: String, touch: bool,
		names: InterestNames) -> float:
	y = _caption(items, x, y, w, title)
	if rows.is_empty():
		return _note(items, x, y, w, empty_note)
	var row_h := streak_row_h(touch)
	for raw in rows:
		var row: Dictionary = raw
		var box := Rect2(x, y, w, row_h)
		items.append({"id": EntityLabel.club_door(str(row.get("club_id", ""))),
			"kind": "streakrow", "row": row,
			"value": "%d%s" % [int(row.get("streak", 0)), suffix], "rect": box})
		names.add(box, str(row.get("club_id", "")))
		y += row_h + ROW_GAP
	return y


static func _caption(items: Array, x: float, y: float, w: float, label: String) -> float:
	items.append({"id": "", "kind": "caption", "label": label,
		"rect": Rect2(x, y, w, CAPTION_H)})
	return y + CAPTION_H + CAPTION_AFTER


static func _note(items: Array, x: float, y: float, w: float, label: String) -> float:
	var h: float = SheetLane.line_h(SheetLane.NOTE_H, 6.0, UiTheme.medium(),
		SheetLane.NOTE_TEXT_SIZE)
	items.append({"id": "", "kind": "note", "label": label, "rect": Rect2(x, y, w, h)})
	return y + h + NOTE_AFTER
