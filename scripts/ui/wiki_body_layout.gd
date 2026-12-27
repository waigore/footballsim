class_name WikiBodyLayout
extends RefCounted


const MARGIN := 6.0
const COMPACT_MARGIN := 0.0
const GAP := 14.0
const COMPACT_GAP := 6.0
const SECTION_H := 30.0
const SECTION_COMPACT_H := 18.0
const NOTE_H := 24.0
const KV_H := 34.0
const BAR_H := 24.0
const SPARK_H := 116.0
const SPARK_COMPACT_H := 96.0
const CURVE_H := 156.0
const CURVE_COMPACT_H := 136.0
const MINI_CURVE_H := 116.0
const MINI_CURVE_COMPACT_H := 112.0
const CHIP_H := 34.0
const HEADER_ROW := 22.0
const GRID_HEAD := 20.0
const GRID_ROW := 26.0
const GRID_COMPACT_ROW := 22.0
const DOOR_H := 34.0
const TAP_ROW_H := 49.0
const HSCROLL_H := 12.0
const NOTE_TOP := 4.0
const NOTE_LINE_H := 14.0
const NOTE_BOTTOM := 6.0
const KV_LABEL_H := 16.0
const KV_VALUE_LINE := 24.0
const KV_DESC_LINE := 14.0
const KV_BOTTOM := 4.0
const FACT_LABEL_H := 15.0
const FACT_VALUE_LINE := 17.0
const FACT_LABEL_SHARE := 0.32
const FACT_BOTTOM := 4.0


static func build(blocks: Array, width: float, compact: bool = false,
		touch: bool = false) -> Dictionary:
	var rows: Array = []
	var y := COMPACT_MARGIN if compact else MARGIN
	var row_h := 24.0 if compact else 22.0
	if touch:
		row_h = TAP_ROW_H
	var index := 0
	while index < blocks.size():
		var block: Dictionary = blocks[index]
		var kind := str(block.get("k", ""))
		if kind == "chips" and bool(block.get("strip", false)) and compact:
			index += 1
			continue
		if kind == "curve" and bool(block.get("mini", false)):
			var group: Array = []
			while index < blocks.size():
				var next: Dictionary = blocks[index]
				if str(next.get("k", "")) != "curve" or not bool(next.get("mini", false)):
					break
				group.append(next)
				index += 1
			y = _append_curve_group(rows, group, width, compact, y)
			y += COMPACT_GAP if compact else GAP
			continue
		y = _append_block(rows, block, width, compact, row_h, y)
		y += COMPACT_GAP if compact else GAP
		index += 1
	var bottom := 0.0
	var hmax := 0.0
	for row in rows:
		var rect: Rect2 = row["rect"]
		bottom = maxf(bottom, rect.end.y)
		hmax = maxf(hmax, float((row as Dictionary).get("hscroll_max", 0.0)))
	return {"rows": rows, "height": bottom, "hscroll_max": hmax}


static func _append_block(rows: Array, block: Dictionary, width: float,
		compact: bool, row_h: float, y: float) -> float:
	match str(block.get("k", "")):
		"section":
			return _append_section(rows, block, width, compact, y)
		"note":
			return _append_note(rows, block, width, y)
		"kv":
			return _append_kv(rows, block, width, compact, y)
		"facts":
			return _append_facts(rows, block, width, compact, y)
		"bars":
			return _append_bars(rows, block, width, y)
		"grid":
			return _append_grid(rows, block, width, compact, y)
		"door":
			return _append_door(rows, block, width, y)
		"spark":
			return _append_spark(rows, block, width, compact, y)
		"curve":
			return _append_curve(rows, block, width, compact, y)
		"chips":
			return _append_chips(rows, block, width, compact, y)
		"table":
			return _append_table(rows, block, width, row_h, y)
	return y


static func _append_section(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var h: float = SECTION_COMPACT_H if compact else SECTION_H
	rows.append({"k": "section", "rect": Rect2(0.0, y, width, h), "text": str(block.get("text", ""))})
	return y + h


static func _append_note(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var text := str(block.get("text", ""))
	var count := WikiWrap.lines(UiTheme.medium(), text, 10, width)
	var h: float = maxf(NOTE_H, NOTE_TOP + float(count) * NOTE_LINE_H + NOTE_BOTTOM)
	rows.append({"k": "note", "rect": Rect2(0.0, y, width, h), "text": text})
	return y + h


static func _append_kv(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var stack := compact and bool(block.get("stack_compact", false))
	var cols := 1 if stack else (2 if compact else 3)
	var wrap := bool(block.get("wrap", false))
	var items: Array = block.get("items", [])
	var lines := int(ceil(float(items.size()) / float(cols)))
	var card := bool(block.get("card", false))
	for line in range(lines):
		var slice: Array = items.slice(line * cols, mini((line + 1) * cols, items.size()))
		var h := KV_H
		if wrap:
			var col_w := width / float(cols)
			for raw in slice:
				h = maxf(h, _kv_item_height(raw, col_w, stack))
		rows.append({"k": "kv", "rect": Rect2(0.0, y, width, h), "items": slice,
			"cols": cols, "wrap": wrap, "stack": stack, "card": card,
			"card_first": card and line == 0, "card_last": card and line == lines - 1})
		y += h
	return y


static func _kv_item_height(item: Variant, col_w: float, stack: bool) -> float:
	var parts: Array = item
	var label := str(parts[0])
	var value := str(parts[1])
	var big: bool = parts.size() > 2 and bool(parts[2])
	var desc := str(parts[3]) if parts.size() > 3 else ""
	var desc_lines := WikiWrap.lines(UiTheme.medium(), desc, 10, col_w) if desc != "" else 0
	if stack:
		var title_lines := WikiWrap.lines(UiTheme.bold(), "%s · %s" % [label, value], 10, col_w)
		return maxf(KV_H, float(title_lines) * KV_LABEL_H
			+ float(desc_lines) * KV_DESC_LINE + KV_BOTTOM)
	var value_lines := WikiWrap.lines(UiTheme.bold(), value, 17 if big else 13, col_w)
	return maxf(KV_H, KV_LABEL_H + float(value_lines) * KV_VALUE_LINE
		+ float(desc_lines) * KV_DESC_LINE + KV_BOTTOM)


static func _append_facts(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var items: Array = block.get("items", [])
	var label_w: float = 0.0 if compact else width * FACT_LABEL_SHARE
	var value_w: float = width if compact else maxf(width - label_w - 8.0, 1.0)
	for raw in items:
		var item: Dictionary = raw
		var label := str(item.get("label", ""))
		var value := str(item.get("value", ""))
		var label_lines := WikiWrap.lines(UiTheme.bold(), label, 10,
			width if compact else maxf(label_w, 1.0))
		var value_lines := WikiWrap.lines(UiTheme.bold(), value, 12, value_w)
		var h := 0.0
		if compact:
			h = float(label_lines) * FACT_LABEL_H + float(value_lines) * FACT_VALUE_LINE \
				+ FACT_BOTTOM
		else:
			h = maxf(float(label_lines) * FACT_LABEL_H,
				float(value_lines) * FACT_VALUE_LINE) + FACT_BOTTOM
		rows.append({"k": "fact", "rect": Rect2(0.0, y, width, maxf(h, KV_H)),
			"label": label, "value": value, "stack": compact, "label_w": label_w})
		y += maxf(h, KV_H)
	return y


static func _append_bars(rows: Array, block: Dictionary, width: float, y: float) -> float:
	for item in block.get("items", []):
		rows.append({"k": "bar", "rect": Rect2(0.0, y, width, BAR_H),
			"label": str(item[0]), "value": float(item[1])})
		y += BAR_H
	return y + 4.0


static func _append_grid(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var grid_cols := 2 if compact else int(block.get("cols", 3))
	var grid_row_h: float = GRID_COMPACT_ROW if compact else GRID_ROW
	var groups: Array = block.get("groups", [])
	var lines := int(ceil(float(groups.size()) / float(maxi(grid_cols, 1))))
	for line in range(lines):
		var chunk: Array = groups.slice(line * grid_cols, mini((line + 1) * grid_cols, groups.size()))
		var deepest := 0
		for group in chunk:
			deepest = maxi(deepest, (group as Dictionary).get("cells", []).size())
		var h: float = GRID_HEAD + float(deepest) * grid_row_h + 6.0
		rows.append({
			"k": "gridrow", "rect": Rect2(0.0, y, width, h), "groups": chunk,
			"cols": grid_cols, "rows": deepest, "row_h": grid_row_h,
		})
		y += h
	return y + 4.0


static func _append_door(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var items: Array = block.get("items", [])
	var door_w: float = width / float(maxi(items.size(), 1))
	for i in range(items.size()):
		var door: Dictionary = items[i]
		rows.append({
			"k": "door", "rect": Rect2(door_w * float(i), y, door_w - 8.0, DOOR_H),
			"text": str(door.get("text", "")), "id": str(door.get("id", "")),
			"accent": str(door.get("accent", "")), "on": bool(door.get("on", false)),
		})
	return y + DOOR_H


static func _append_spark(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var h: float = SPARK_COMPACT_H if compact else SPARK_H
	rows.append({
		"k": "spark", "rect": Rect2(0.0, y, width, h), "points": block.get("points", []),
		"clubs": int(block.get("clubs", 0)), "place": int(block.get("place", 0)),
		"best": int(block.get("best", 0)), "worst": int(block.get("worst", 0)),
		"accent": str(block.get("accent", "")),
	})
	return y + h


static func _append_curve(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var h: float = CURVE_COMPACT_H if compact else CURVE_H
	rows.append({
		"k": "curve", "rect": Rect2(0.0, y, width, h),
		"history": block.get("history", []), "projection": block.get("projection", []),
		"y_min": int(block.get("y_min", 0)), "y_max": int(block.get("y_max", 100)),
		"age_min": float(block.get("age_min", 16.0)),
		"age_max": float(block.get("age_max", 38.0)),
		"current": block.get("current", []), "peak": float(block.get("peak", 0.0)),
		"label": str(block.get("label", "")),
		"accent": str(block.get("accent", "")),
	})
	return y + h


static func _append_curve_group(rows: Array, blocks: Array, width: float,
		compact: bool, y: float) -> float:
	var cols: int = 1 if compact else 2
	var gap := 6.0
	var cell_h: float = MINI_CURVE_COMPACT_H if compact else MINI_CURVE_H
	var cell_w: float = maxf((width - gap * float(cols - 1)) / float(cols), 20.0)
	for i in range(blocks.size()):
		var col: int = i % cols
		var line := int(i / cols)
		var block: Dictionary = (blocks[i] as Dictionary).duplicate(true)
		block["k"] = "curve"
		block["mini"] = true
		block["rect"] = Rect2(float(col) * (cell_w + gap),
			y + float(line) * (cell_h + gap), cell_w, cell_h)
		rows.append(block)
	if blocks.is_empty():
		return y
	var lines := int(ceil(float(blocks.size()) / float(cols)))
	return y + float(lines) * cell_h + float(lines - 1) * gap


static func _append_chips(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var per := 4 if compact else 8
	var chips: Array = block.get("items", [])
	var chip_w := width / float(per)
	for i in range(chips.size()):
		var line := int(i / per)
		var rect := Rect2(float(i % per) * chip_w, y + float(line) * CHIP_H, chip_w - 8.0, CHIP_H - 6.0)
		var chip: Dictionary = chips[i]
		rows.append({
			"k": "chip", "rect": rect, "text": str(chip.get("text", "")),
			"accent": str(chip.get("accent", "")), "target": chip.get("target", {}),
			"flag": chip.get("flag", null),
		})
	return y + CHIP_H * float(ceil(float(chips.size()) / float(per)))


static func _append_table(rows: Array, block: Dictionary, width: float,
		row_h: float, y: float) -> float:
	var cols: Array = block.get("cols", [])
	var table_rows: Array = block.get("rows", [])
	var open_pad := false
	for raw in table_rows:
		if not ((raw as Dictionary).get("target", {}) as Dictionary).is_empty():
			open_pad = true
			break
	var pad: float = WikiTableLayout.OPEN_PAD if open_pad else 0.0
	var fixed := bool(block.get("fixed", false))
	var widths: Array = []
	var total_w := width
	var overflow := false
	if fixed:
		var built := WikiTableLayout.fixed_widths(block, maxf(width - pad, 0.0))
		widths = built["widths"]
		total_w = float(built["content"])
		overflow = bool(built["overflow"])
	else:
		widths = _widths(block, cols.size())
	var pinned := int(block.get("pinned", 0))
	var view_w: float = maxf(width - pad, 0.0)
	var head_index := rows.size()
	rows.append({
		"k": "thead", "rect": Rect2(0.0, y, width, HEADER_ROW), "cols": cols,
		"widths": widths, "text_cols": block.get("text_cols", [1]), "index": -1,
		"sticky": true, "open_pad": open_pad, "abs": fixed, "pinned": pinned,
		"overflow": overflow, "content_w": total_w,
		"hscroll_max": maxf(total_w - view_w, 0.0) if overflow else 0.0,
	})
	y += HEADER_ROW
	for i in range(table_rows.size()):
		var tr: Dictionary = table_rows[i]
		rows.append({
			"k": "trow", "rect": Rect2(0.0, y, width, row_h), "cells": tr.get("cells", []),
			"widths": widths, "cols": cols, "target": tr.get("target", {}),
			"accent": str(tr.get("accent", "")), "index": i,
			"open_pad": open_pad,
			"club_cell": int(tr.get("club_cell", block.get("club_cell", -1))),
			"text_cols": block.get("text_cols", [1]),
			"dates": tr.get("dates", {}),
			"action": tr.get("action", {}),
			"abs": fixed, "pinned": pinned, "overflow": overflow, "content_w": total_w,
			"flag_col": int(block.get("flag_col", -1)), "flag": str(tr.get("flag", "")),
		})
		y += row_h
	if overflow:
		rows.append({
			"k": "hscroll", "rect": Rect2(0.0, y, width, HSCROLL_H),
			"content_w": total_w, "view_w": view_w,
		})
		y += HSCROLL_H
	rows[head_index]["table_end"] = y
	return y + 6.0


static func name_zones(row: Dictionary, rect: Rect2) -> Array:
	var target: Dictionary = row.get("target", {})
	var page := str(target.get("page", ""))
	var kind := InterestNames.CLUB
	if page == WikiModel.PLAYER:
		kind = InterestNames.PLAYER
	elif page != WikiModel.TEAM:
		return []
	if str(row.get("k", "")) == "chip":
		return [{"rect": rect, "id": str(target.get("id", "")), "kind": kind}]
	var idx := int(row.get("club_cell", -1))
	var cells: Array = row.get("cells", [])
	if idx < 0 or idx >= cells.size():
		return []
	var x := WikiTableLayout.cell_start(row, idx, rect)
	return [{
		"rect": Rect2(x, rect.position.y,
			WikiTableLayout.cell_width(row, idx, rect), rect.size.y),
		"id": str(target["id"]),
		"kind": kind,
	}]


static func date_zones(row: Dictionary, top: float) -> Array:
	if str(row.get("k", "")) != "trow":
		return []
	var dates: Dictionary = row.get("dates", {})
	if dates.is_empty():
		return []
	var cells: Array = row.get("cells", [])
	var rect: Rect2 = row["rect"]
	var out: Array = []
	for i in range(cells.size()):
		if dates.has(i):
			out.append({
				"rect": Rect2(WikiTableLayout.cell_start(row, i, rect), top + 2.0,
					WikiTableLayout.cell_width(row, i, rect), rect.size.y - 4.0),
				"date": str(dates[i]),
			})
	return out


static func _widths(block: Dictionary, count: int) -> Array:
	if block.has("widths"):
		var given: Array = block["widths"]
		if given.size() == count:
			return given
	var out: Array = []
	var width := 1.0 / float(maxi(count, 1))
	for i in range(count):
		out.append(width)
	return out
