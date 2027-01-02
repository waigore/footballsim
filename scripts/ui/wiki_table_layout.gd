class_name WikiTableLayout
extends RefCounted


const HEADER_ROW := 22.0
const TOUCH_HEADER := UiTokens.TAP_H
const HEAD_PX := &"label"
const HEAD_LINE := 14.0
const ARROW_GAP := 3.0
const HSCROLL_H := 12.0
const ROW_LEAD := 6.0
const OPEN_PAD := 16.0


static func open_space(row: Dictionary) -> float:
	return OPEN_PAD if bool(row.get("open_pad", false)) else 0.0


static func row_height(base: float) -> float:
	return ChromeRhythm.pitch(base, UiTheme.medium(), &"body")


static func head_height(touch: bool, arrow_below: bool) -> float:
	var font: Font = UiTheme.bold()
	var role: StringName = HEAD_PX
	var single: float = TOUCH_HEADER if touch else ChromeRhythm.pitch(HEADER_ROW, font, role)
	if not arrow_below:
		return single
	return maxf(single, ChromeRhythm.stack_pitch(HEADER_ROW, ChromeRhythm.INSET_Y,
		font, role, role, 0.0))


static func head_baselines(height: float, arrow_below: bool) -> Array:
	var font: Font = UiTheme.bold()
	var role: StringName = HEAD_PX
	if arrow_below:
		return ChromeRhythm.stack_baselines(height, ChromeRhythm.INSET_Y, font, role, role, 0.0)
	return [ChromeRhythm.row_baseline(height, font, role)]


static func cell_baseline(height: float) -> float:
	return ChromeRhythm.row_baseline(height, UiTheme.medium(), &"body")


static func inner_width(row: Dictionary, rect: Rect2) -> float:
	if bool(row.get("abs", false)):
		return float(row.get("content_w", rect.size.x))
	return maxf(rect.size.x - ROW_LEAD - open_space(row), 0.0)


static func append_table(rows: Array, block: Dictionary, width: float,
		row_h: float, y: float, touch: bool = false) -> float:
	var cols: Array = block.get("cols", [])
	var fixed := bool(block.get("fixed", false))
	var table_rows: Array = block.get("rows", [])
	var open_pad := false
	for raw in table_rows:
		if not ((raw as Dictionary).get("target", {}) as Dictionary).is_empty():
			open_pad = true
			break
	var pad: float = OPEN_PAD if open_pad else 0.0
	var widths: Array = []
	var total_w := width
	var overflow := false
	if fixed:
		var built := fixed_widths(block, maxf(width - pad, 0.0))
		widths = built["widths"]
		total_w = float(built["content"])
		overflow = bool(built["overflow"])
	else:
		widths = _widths(block, cols.size())
	var pinned := int(block.get("pinned", 0))
	var view_w: float = maxf(width - pad, 0.0)
	var sort_col := str(block.get("sort_col", ""))
	var sort_dir := str(block.get("sort_dir", ""))
	var col_ids: Array = block.get("col_ids", [])
	var sortable: Array = block.get("sortable", [])
	var active := col_ids.find(sort_col) if sort_col != "" else -1
	var below := false
	if not touch and active >= 0 and active < cols.size() and active < sortable.size() \
			and bool(sortable[active]) and (sort_dir == WikiTableSort.DIR_ASC
				or sort_dir == WikiTableSort.DIR_DESC):
		var cw := _column_width(fixed, widths, active, view_w)
		below = head_arrow_below(str(cols[active]), cw, sort_dir)
	var head_h: float = head_height(touch, below)
	var head_index := rows.size()
	rows.append({
		"k": "thead", "rect": Rect2(0.0, y, width, head_h), "cols": cols,
		"widths": widths, "text_cols": block.get("text_cols", [1]), "index": -1,
		"sticky": true, "open_pad": open_pad, "abs": fixed, "pinned": pinned,
		"overflow": overflow, "content_w": total_w,
		"hscroll_max": maxf(total_w - view_w, 0.0) if overflow else 0.0,
		"table_id": str(block.get("table_id", "")), "col_ids": col_ids,
		"sortable": sortable, "sort_dirs": block.get("sort_dirs", {}),
		"sort_col": sort_col, "sort_dir": sort_dir, "touch": touch,
	})
	y += head_h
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


static func fixed_widths(block: Dictionary, width: float) -> Dictionary:
	var mins: Array = block.get("min_widths", [])
	var widths: Array = []
	var total := 0.0
	for raw in mins:
		var w := float(raw)
		widths.append(w)
		total += w
	var overflow := total > width + 0.01
	if not overflow and widths.size() > 1:
		widths[1] = float(widths[1]) + (width - total)
	return {"widths": widths, "content": total, "overflow": overflow}


static func cell_width(row: Dictionary, index: int, rect: Rect2) -> float:
	var widths: Array = row["widths"]
	if bool(row.get("abs", false)):
		return float(widths[index])
	return inner_width(row, rect) * float(widths[index])


static func cell_start(row: Dictionary, index: int, rect: Rect2) -> float:
	var widths: Array = row["widths"]
	if bool(row.get("abs", false)):
		var x := rect.position.x
		for i in range(mini(index, widths.size())):
			x += float(widths[i])
		if index >= int(row.get("pinned", 0)):
			x -= float(row.get("scroll_x", 0.0))
		return x
	var x2: float = rect.position.x + ROW_LEAD
	for i in range(mini(index, widths.size())):
		x2 += inner_width(row, rect) * float(widths[i])
	return x2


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
				"rect": Rect2(cell_start(row, i, rect), top + 2.0,
					cell_width(row, i, rect), rect.size.y - 4.0),
				"date": str(dates[i]),
			})
	return out


static func head_arrow_below(label: String, cw: float, dir: String) -> bool:
	if dir != WikiTableSort.DIR_ASC and dir != WikiTableSort.DIR_DESC:
		return false
	var room: float = maxf(cw - 8.0, 0.0)
	var font := UiTheme.bold()
	var text_w: float = ChromeRhythm.width(font, label, HEAD_PX)
	var glyph: String = WikiTableSort.ARROW_UP if dir == WikiTableSort.DIR_ASC \
		else WikiTableSort.ARROW_DOWN
	var arrow_w: float = ChromeRhythm.width(font, glyph, HEAD_PX)
	return text_w + ARROW_GAP + arrow_w > room


static func head_column(row: Dictionary, x: float) -> int:
	var cols: Array = row.get("cols", [])
	var widths: Array = row.get("widths", [])
	if cols.is_empty() or widths.is_empty():
		return -1
	if bool(row.get("abs", false)):
		return _abs_head_column(row, x)
	var rect: Rect2 = row.get("rect", Rect2())
	var base_w: float = maxf(rect.size.x - open_space(row), 0.0)
	var cursor := 0.0
	for i in range(cols.size()):
		var cw: float = base_w * float(widths[i])
		if x >= cursor and x < cursor + cw:
			return i
		cursor += cw
	return -1


static func _abs_head_column(row: Dictionary, x: float) -> int:
	var cols: Array = row.get("cols", [])
	var widths: Array = row.get("widths", [])
	var prefix := column_prefix(widths)
	var pinned := mini(int(row.get("pinned", 0)), cols.size())
	for i in range(pinned):
		var left := float(prefix[i])
		if x >= left and x < left + float(widths[i]):
			return i
	var pin_w: float = float(prefix[pinned]) if pinned < prefix.size() else 0.0
	var rect: Rect2 = row.get("rect", Rect2())
	var limit: float = maxf(rect.size.x - open_space(row), 0.0)
	if x < pin_w or x >= limit:
		return -1
	var sx := float(row.get("scroll_x", 0.0))
	for i in range(pinned, cols.size()):
		var left := float(prefix[i]) - sx
		if x >= left and x < left + float(widths[i]):
			return i
	return -1


static func _column_width(fixed: bool, widths: Array, index: int, base_w: float) -> float:
	if index < 0 or index >= widths.size():
		return 0.0
	if fixed:
		return float(widths[index])
	return base_w * float(widths[index])


static func column_prefix(widths: Array) -> Array:
	var out := [0.0]
	for raw in widths:
		out.append(float(out[out.size() - 1]) + float(raw))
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
