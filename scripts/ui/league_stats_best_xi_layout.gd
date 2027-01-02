class_name LeagueStatsBestXiLayout
extends RefCounted


const PAD := 12.0
const CARD_GAP := 12.0
const LINE_GAP := 12.0
const CARD_MIN_W := 190.0
const CARD_MAX_W := 250.0
const CARD_BASE_H := 84.0
const CARD_PAD := 10.0
const HEADER_H := 18.0
const HEADER_AFTER := 10.0
const ROW_GAP := 4.0
const LIST_GAP := 8.0
const LIST_CARD_GAP := 10.0
const TRAILING_AIR := 24.0
const WIDE_MIN := 900.0
const MID_MIN := 640.0
const LIST_BASE_H := 48.0
const CLUB_DOOR_FRAC := 0.62
const PLAYER_HOLD_FRAC := 0.55


static func layout(items: Array, vp: Vector2, top: float, view: Dictionary, touch: bool,
		names: InterestNames) -> float:
	var best: Dictionary = view.get("best_xi", {})
	var y := LeagueStatsBar.compact(items, vp, top, view, LeagueStatsTabs.MATCHDAYS, touch)
	if not bool(best.get("available", true)):
		y = _note(items, 24.0, y, vp.x - 48.0, str(best.get("note", "")))
		items.append({"id": "", "kind": "", "rect": Rect2(24.0, y + TRAILING_AIR, 1.0, 0.0)})
		return y + TRAILING_AIR
	y = _header(items, vp, y, best)
	if vp.x >= WIDE_MIN:
		y = _formation(items, vp, y, best, touch, names)
	else:
		y = _lineup(items, vp, y, best, touch, names)
	items.append({"id": "", "kind": "", "rect": Rect2(24.0, y + TRAILING_AIR, 1.0, 0.0)})
	return y + TRAILING_AIR


static func _header(items: Array, vp: Vector2, y: float, best: Dictionary) -> float:
	var width := vp.x - 48.0
	items.append({"id": "", "kind": "caption", "label": str(best.get("header", "")),
		"rect": Rect2(24.0, y, width, HEADER_H)})
	items.append({"id": "", "kind": "status", "label": str(best.get("sub", "")),
		"rect": Rect2(24.0, y, width, HEADER_H)})
	return y + HEADER_H + HEADER_AFTER


static func card_height() -> float:
	var label_f: Font = UiTypography.font(StatsBestXiRows.POS_SIZE)
	var name_f: Font = UiTypography.font(StatsBestXiRows.NAME_SIZE)
	var small_f: Font = UiTypography.font(StatsBestXiRows.CLUB_SIZE)
	var span: float = ChromeRhythm.box_h(label_f, StatsBestXiRows.POS_SIZE) + 4.0 \
		+ ChromeRhythm.box_h(name_f, StatsBestXiRows.NAME_SIZE) + 4.0 \
		+ ChromeRhythm.box_h(small_f, StatsBestXiRows.CLUB_SIZE)
	return maxf(CARD_BASE_H, span + 28.0)


static func list_row_height(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.stack_pitch(LIST_BASE_H, 4.0,
		UiTypography.font(StatsBestXiRows.NAME_SIZE), StatsBestXiRows.NAME_SIZE,
		StatsBestXiRows.CLUB_SIZE, 3.0), touch)


static func _formation(items: Array, vp: Vector2, y: float, best: Dictionary,
		touch: bool, names: InterestNames) -> float:
	var width := vp.x - 48.0
	var inner := width - PAD * 2.0
	var card_h := card_height()
	var total_h := 4.0 * card_h + 3.0 * LINE_GAP + PAD * 2.0
	items.append({"id": "", "kind": "bestxiframe", "rect": Rect2(24.0, y, width, total_h)})
	var slots_map: Dictionary = best.get("slots", {})
	var mode := str(best.get("mode", "season"))
	var cur_y := y + PAD
	for raw_line in LeagueStatsBestXiModel.LINES:
		var line: Dictionary = raw_line
		var slots: Array = line["slots"]
		var card_w: float = clampf((inner - CARD_GAP * 3.0) / 4.0, CARD_MIN_W, CARD_MAX_W)
		var total_w: float = float(slots.size()) * card_w \
			+ float(maxi(slots.size() - 1, 0)) * CARD_GAP
		var start_x := 24.0 + (width - total_w) * 0.5
		for i in range(slots.size()):
			var slot := int(slots[i])
			var box := Rect2(start_x + float(i) * (card_w + CARD_GAP), cur_y, card_w, card_h)
			var row: Dictionary = slots_map.get(slot, {})
			if row.is_empty():
				items.append({"id": "", "kind": "bestxicard", "placeholder": true,
					"row": {}, "rect": box})
				continue
			var shown: Dictionary = row.duplicate()
			shown["position"] = str(LeagueStatsBestXiModel.SLOT_FAMILY.get(slot, ""))
			items.append({"id": EntityLabel.player_door(str(row.get("id", ""))),
				"kind": "bestxicard", "row": shown, "rect": box,
				"rating": LeagueStatsBestXiModel.rating_text(row, mode),
				"output": LeagueStatsBestXiModel.output_text(row, slot, mode)})
			names.add_player(Rect2(box.position.x, box.position.y, box.size.x,
				box.size.y * PLAYER_HOLD_FRAC), str(row.get("id", "")))
			_club_door(items, box, row, CLUB_DOOR_FRAC)
		cur_y += card_h + LINE_GAP
	return cur_y - LINE_GAP + PAD


static func _lineup(items: Array, vp: Vector2, y: float, best: Dictionary, touch: bool,
		names: InterestNames) -> float:
	var width := vp.x - 48.0
	var cols := 2 if vp.x >= MID_MIN else 1
	var card_w: float = (width - LIST_CARD_GAP) * 0.5 if cols == 2 else width
	var row_h := list_row_height(touch)
	var slots_map: Dictionary = best.get("slots", {})
	var mode := str(best.get("mode", "season"))
	for raw_line in LeagueStatsBestXiModel.LINES:
		var line: Dictionary = raw_line
		y = _caption(items, 24.0, y, width, str(line.get("label", "")))
		var slots: Array = line["slots"]
		var col := 0
		for slot_raw in slots:
			var slot := int(slot_raw)
			var x := 24.0 + float(col) * (card_w + LIST_CARD_GAP)
			var box := Rect2(x, y, card_w, row_h)
			var row: Dictionary = slots_map.get(slot, {})
			if row.is_empty():
				items.append({"id": "", "kind": "bestxirow", "placeholder": true,
					"row": {}, "rect": box})
			else:
				var shown: Dictionary = row.duplicate()
				shown["position"] = str(LeagueStatsBestXiModel.SLOT_FAMILY.get(slot, ""))
				items.append({"id": EntityLabel.player_door(str(row.get("id", ""))),
					"kind": "bestxirow", "row": shown, "rect": box,
					"value": "%s · %s" % [
						LeagueStatsBestXiModel.rating_text(row, mode),
						LeagueStatsBestXiModel.output_text(row, slot, mode)]})
				names.add_player(Rect2(x, box.position.y, card_w * 0.55,
					row_h * 0.5), str(row.get("id", "")))
				_club_door(items, box, row, 0.5)
			col += 1
			if col >= cols:
				col = 0
				y += row_h + ROW_GAP
		if col > 0:
			y += row_h + ROW_GAP
		y += LIST_GAP
	return y


static func _club_door(items: Array, box: Rect2, row: Dictionary, frac: float) -> void:
	var club_id := str(row.get("club_id", ""))
	if club_id == "":
		return
	var top := box.position.y + box.size.y * frac + 2.0
	items.append({"id": EntityLabel.club_door(club_id), "kind": "", "nested": true,
		"rect": Rect2(box.position.x + 2.0, top, box.size.x - 4.0,
			maxf(box.end.y - top, 0.0))})


static func _caption(items: Array, x: float, y: float, w: float, label: String) -> float:
	items.append({"id": "", "kind": "caption", "label": label,
		"rect": Rect2(x, y, w, HEADER_H)})
	return y + HEADER_H + 6.0


static func _note(items: Array, x: float, y: float, w: float, label: String) -> float:
	var h: float = SheetLane.line_h(SheetLane.NOTE_H, 6.0, UiTheme.medium(),
		SheetLane.NOTE_TEXT_SIZE)
	items.append({"id": "", "kind": "note", "label": label, "rect": Rect2(x, y, w, h)})
	return y + h + 10.0
