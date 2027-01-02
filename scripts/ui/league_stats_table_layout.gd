class_name LeagueStatsTableLayout
extends RefCounted


const Pager := preload("res://scripts/ui/league_stats_pager.gd")

const MID_MIN := 640.0
const COL_GAP := 10.0
const MIN_STAT_W := 26.0
const RANK_W := 24.0
const MARK_W := 16.0
const ENTITY_MIN := 132.0
const ENTITY_FLOOR := 64.0
const HEAD_BASE := 30.0
const HEAD_PITCH := 6.0
const PIP_GAP := 4.0
const PIP_MIN_W := 7.0
const CAPTION_H := 16.0
const ROW_BASE := 34.0
const ROW_PLAYER_BASE := 48.0
const ROW_INSET := 4.0
const STACK_AIR := 3.0
const ROW_GAP := 2.0
const NOTE_H := 20.0
const NOTE_GAP := 6.0
const PAGER_GAP := 10.0
const TRAILING_AIR := 24.0


static func head_height(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.pitch(HEAD_BASE,
		UiTypography.font(StatsTableRows.HEAD_SIZE), StatsTableRows.HEAD_SIZE,
		HEAD_PITCH), touch)


static func row_height(touch: bool, player: bool) -> float:
	var font: Font = UiTypography.font(StatsTableRows.NAME_SIZE)
	var base := ROW_PLAYER_BASE
	if player:
		base = ChromeRhythm.stack_pitch(ROW_PLAYER_BASE, ROW_INSET, font,
			StatsTableRows.NAME_SIZE, StatsTableRows.CLUB_SIZE, STACK_AIR)
	else:
		base = ChromeRhythm.pitch(ROW_BASE, font, StatsTableRows.NAME_SIZE, 8.0)
	return UiChrome.tap_h(base, touch)


static func columns(table: Dictionary, width: float) -> Array:
	var wide := float(table.get("wide_min", 900.0))
	if width >= wide:
		return table.get("cols_wide", [])
	if width >= MID_MIN:
		return table.get("cols_mid", [])
	return table.get("cols_narrow", [])


static func bands(cols: Array, rows: Array, width: float, sort_col: String,
		title: String) -> Dictionary:
	var head_font: Font = UiTypography.font(StatsTableRows.HEAD_SIZE)
	var cell_font: Font = UiTypography.font(StatsTableRows.CELL_SIZE)
	var pip_font: Font = UiTypography.font(StatsTableRows.PIP_SIZE)
	var pip_w: float = maxf(UiChrome.text_width(pip_font, "W", StatsTableRows.PIP_SIZE),
		PIP_MIN_W)
	var form_w: float = pip_w * 5.0 + PIP_GAP * 4.0
	var widths := {}
	var stat_ids: Array = []
	var fixed_total := 0.0
	for raw in cols:
		var col: Dictionary = raw
		var kind := str(col.get("kind", "stat"))
		var id := str(col.get("id", ""))
		var w := 0.0
		if kind == "rank":
			w = MARK_W + RANK_W
		elif kind == "entity":
			continue
		elif kind == "form":
			w = form_w + COL_GAP
		else:
			w = _stat_w(col, rows, head_font, cell_font, sort_col == id) + COL_GAP
			stat_ids.append(id)
		widths[id] = w
		fixed_total += w
	widths["__entity__"] = 0.0
	var entity_w := width - fixed_total
	if entity_w < ENTITY_MIN and "entity" in _col_ids(cols):
		var deficit := ENTITY_MIN - entity_w
		var shrinkable: Array = []
		var room := 0.0
		for id in stat_ids:
			var floor_w: float = MIN_STAT_W + COL_GAP
			var extra: float = maxf(float(widths[id]) - floor_w, 0.0)
			if extra > 0.0:
				shrinkable.append(id)
				room += extra
		if room > 0.0:
			var factor: float = minf(deficit / room, 1.0)
			for id in shrinkable:
				widths[id] = float(widths[id]) \
					- maxf(float(widths[id]) - MIN_STAT_W - COL_GAP, 0.0) * factor
		fixed_total = 0.0
		for raw in cols:
			var cid := str((raw as Dictionary).get("id", ""))
			if str((raw as Dictionary).get("kind", "stat")) != "entity":
				fixed_total += float(widths.get(cid, 0.0))
		entity_w = width - fixed_total
	entity_w = maxf(entity_w, ENTITY_FLOOR)
	widths["entity"] = entity_w
	var x := 0.0
	var out: Array = []
	var entity := {"x": 0.0, "w": entity_w}
	for raw in cols:
		var col: Dictionary = raw
		var id := str(col.get("id", ""))
		var kind := str(col.get("kind", "stat"))
		var w := float(widths.get(id, 0.0))
		if kind == "entity":
			entity = {"x": x, "w": w}
			out.append({"col": col, "x": x, "w": w, "area": w,
				"align": "l", "tail": 0.0})
			x += w
		elif kind == "rank":
			out.append({"col": col, "x": MARK_W, "w": RANK_W, "area": RANK_W,
				"align": "l", "tail": 0.0, "span_x": x})
			x += w
		else:
			var area: float = maxf(w - COL_GAP, 1.0)
			var align := "r" if str(col.get("align", "r")) == "r" else "l"
			out.append({"col": col, "x": x, "w": area, "area": area, "align": align,
				"tail": COL_GAP, "span_x": x})
			x += w
	return {"cols": out, "entity": entity, "pip_w": pip_w, "form_w": form_w}


static func _col_ids(cols: Array) -> Array:
	var out: Array = []
	for raw in cols:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


static func _stat_w(col: Dictionary, rows: Array, head_font: Font, cell_font: Font,
		active: bool) -> float:
	var id := str(col.get("id", ""))
	var need: float = UiChrome.text_width(head_font, str(col.get("label", "")),
		StatsTableRows.HEAD_SIZE) + (12.0 if active else 0.0)
	for raw in rows:
		var cell := _cell_of(raw as Dictionary, id)
		need = maxf(need, UiChrome.text_width(cell_font, str(cell.get("text", "")),
			StatsTableRows.CELL_SIZE))
	return maxf(need, MIN_STAT_W)


static func layout(items: Array, vp: Vector2, top: float, table: Dictionary, touch: bool,
		names: InterestNames, title: String) -> Dictionary:
	var width := vp.x - 48.0
	var y := top
	var player := bool(table.get("player", false))
	var rows: Array = table.get("rows", [])
	if not bool(table.get("available", true)):
		y = _notes(items, y, width, table, true)
		return {"y": y, "focus": Rect2()}
	var sort_col := str(table.get("sort_col", ""))
	var cols: Array = columns(table, width)
	var shape := bands(cols, rows, width, sort_col, title)
	var caption := str(table.get("head_caption", ""))
	if caption != "":
		_caption(items, shape, caption, y, width)
		y += CAPTION_H
	var head_h: float = head_height(touch)
	items.append({"id": "", "kind": "statstablehead", "rect": Rect2(24.0, y, width, head_h),
		"cells": _head_cells(shape, table, title)})
	if bool(table.get("sortable", true)):
		for raw in shape["cols"]:
			var entry: Dictionary = raw
			if str((entry["col"] as Dictionary).get("kind", "")) != "stat":
				continue
			items.append({"id": "statscolsort:" + str((entry["col"] as Dictionary).get("id", "")),
				"kind": "", "rect": Rect2(24.0 + float(entry["x"]), y,
					float(entry["w"]), head_h)})
	y += head_h + ROW_GAP
	var row_h: float = row_height(touch, player)
	var focus_rect := Rect2()
	var entity: Dictionary = shape["entity"]
	for raw in rows:
		var row: Dictionary = raw
		var box := Rect2(24.0, y, width, row_h)
		var item := _row_item(row, shape, table, box, player, cols)
		items.append(item)
		if bool(row.get("focus", false)):
			focus_rect = box
		var ent_x := box.position.x + float(entity["x"])
		var ent_w := float(entity["w"])
		if player:
			names.add_player(Rect2(ent_x, box.position.y, ent_w, row_h * 0.5),
				str(row.get("id", "")))
			var club_id := str(row.get("club_id", ""))
			if club_id != "":
				var club_top := box.position.y + row_h * 0.5 + 2.0
				items.append({"id": EntityLabel.club_door(club_id), "kind": "",
					"nested": true, "rect": Rect2(ent_x, club_top, ent_w,
						maxf(row_h * 0.5 - 2.0, 0.0))})
		else:
			names.add(Rect2(ent_x, box.position.y, ent_w, row_h), str(row.get("id", "")))
		y += row_h + ROW_GAP
	if int(table.get("total_pages", 0)) > 1:
		y += PAGER_GAP
		items.append_array(Pager.items(_pager_view(table), width, y, touch))
		y += Pager.chip_h(touch) + PAGER_GAP + 2.0
	y = _notes(items, y, width, table, rows.is_empty())
	items.append({"id": "", "kind": "", "rect": Rect2(24.0, y + TRAILING_AIR, 1.0, 0.0)})
	return {"y": y + TRAILING_AIR, "focus": focus_rect}


static func _pager_view(table: Dictionary) -> Dictionary:
	return {"hub_total_pages": int(table.get("total_pages", 0)),
		"hub_page": int(table.get("page", 0)), "hub_total": int(table.get("total", 0))}


static func _caption(items: Array, shape: Dictionary, text: String, y: float,
		width: float) -> void:
	var form_x := width
	for raw in shape["cols"]:
		var entry: Dictionary = raw
		if str((entry["col"] as Dictionary).get("kind", "")) == "form":
			form_x = float(entry["x"]) + float(entry["w"])
	items.append({"id": "", "kind": "caption", "label": text,
		"rect": Rect2(24.0, y, maxf(form_x, 40.0), CAPTION_H)})


static func _head_cells(shape: Dictionary, table: Dictionary, title: String) -> Array:
	var sort_col := str(table.get("sort_col", ""))
	var desc := bool(table.get("sort_desc", true))
	var out: Array = []
	for raw in shape["cols"]:
		var entry: Dictionary = raw
		var col: Dictionary = entry["col"]
		var kind := str(col.get("kind", "stat"))
		var id := str(col.get("id", ""))
		var text := str(col.get("label", ""))
		if kind == "rank":
			text = "#"
		elif kind == "entity":
			text = title
		var active := kind == "stat" and id == sort_col
		if active:
			text += " ▼" if desc else " ▲"
		out.append({"x": float(entry["x"]), "w": float(entry["area"]), "text": text,
			"align": str(entry["align"]), "tone": "gold" if active else "dim"})
	return out


static func _row_item(row: Dictionary, shape: Dictionary, table: Dictionary, box: Rect2,
		player: bool, cols: Array) -> Dictionary:
	var entity: Dictionary = shape["entity"]
	var sort_col := str(table.get("sort_col", ""))
	var cells: Array = []
	for raw in shape["cols"]:
		var entry: Dictionary = raw
		var col: Dictionary = entry["col"]
		var kind := str(col.get("kind", "stat"))
		if kind == "entity":
			continue
		if kind == "form":
			_append_pips(cells, row, entry, shape)
			continue
		var cell := _cell_of(row, str(col.get("id", "")))
		var tone := str(cell.get("tone", "text"))
		if tone == "text" and kind == "stat" and str(col.get("id", "")) == sort_col:
			tone = "gold"
		cells.append({"x": float(entry["x"]), "w": float(entry["area"]),
			"text": str(cell.get("text", "")), "align": str(entry["align"]),
			"tone": tone,
			"role": StatsTableRows.RANK_SIZE if kind == "rank" \
				else StatsTableRows.CELL_SIZE})
	var door := EntityLabel.player_door(str(row.get("id", ""))) if player \
		else EntityLabel.club_door(str(row.get("id", "")))
	var meta := ""
	if player:
		var parts: Array = []
		if not _has_col(cols, "pos") and str(row.get("position", "")) != "":
			parts.append(str(row.get("position", "")))
		if not _has_col(cols, "age") and int(row.get("age", 0)) > 0:
			parts.append(str(int(row.get("age", 0))))
		if not parts.is_empty():
			meta = " · ".join(PackedStringArray(parts)) + " ·"
	return {"id": door, "kind": "statstablerow", "rect": box, "row": row,
		"player": player, "focus": bool(row.get("focus", false)),
		"starred": bool(row.get("starred", false)),
		"name": str(row.get("name", "")), "meta": meta,
		"sub": str(row.get("club_name", "")),
		"club_id": str(row.get("club_id", "")),
		"flag": not player, "entity_x": float(entity["x"]),
		"entity_w": float(entity["w"]), "cells": cells}


static func _has_col(cols: Array, id: String) -> bool:
	for raw in cols:
		if str((raw as Dictionary).get("id", "")) == id:
			return true
	return false


static func _append_pips(cells: Array, row: Dictionary, entry: Dictionary,
		shape: Dictionary) -> void:
	var pips: Array = row.get("pips", [])
	var padded: Array = []
	for i in range(maxi(5 - pips.size(), 0)):
		padded.append("—")
	padded.append_array(pips)
	var pip_w := float(shape.get("pip_w", PIP_MIN_W))
	for i in range(5):
		var mark := str(padded[i]) if i < padded.size() else "—"
		cells.append({"x": float(entry["x"]) + float(i) * (pip_w + PIP_GAP),
			"w": pip_w, "text": mark, "align": "l", "tone": _pip_tone(mark),
			"role": StatsTableRows.PIP_SIZE})


static func _pip_tone(mark: String) -> String:
	match mark:
		"W":
			return "live"
		"L":
			return "danger"
		"D":
			return "soft"
	return "dim"


static func _cell_of(row: Dictionary, col_id: String) -> Dictionary:
	var cells: Variant = row.get("cells", {})
	if not (cells is Dictionary):
		return {"text": "", "tone": "text"}
	var raw: Variant = (cells as Dictionary).get(col_id, null)
	if raw is Dictionary:
		return raw as Dictionary
	if raw == null:
		return {"text": "", "tone": "text"}
	return {"text": str(raw), "tone": "text"}


static func _notes(items: Array, top: float, width: float, table: Dictionary,
		empty: bool) -> float:
	var y := top
	var label := ""
	if empty:
		label = str(table.get("empty_note", ""))
	if label == "" and not empty:
		label = str(table.get("compare_note", ""))
	if label == "":
		return y
	var h: float = SheetLane.line_h(SheetLane.NOTE_H, 6.0, UiTheme.medium(),
		SheetLane.NOTE_TEXT_SIZE)
	items.append({"id": "", "kind": "note", "label": label,
		"rect": Rect2(24.0, y, width, h)})
	return y + h + NOTE_GAP
