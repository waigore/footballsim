class_name WikiTableLayout
extends RefCounted


const HEADER_ROW := 22.0
const HSCROLL_H := 12.0


static func append_table(rows: Array, block: Dictionary, width: float,
		row_h: float, y: float) -> float:
	var cols: Array = block.get("cols", [])
	var fixed := bool(block.get("fixed", false))
	var widths: Array = []
	var total_w := width
	var overflow := false
	if fixed:
		var built := fixed_widths(block, width)
		widths = built["widths"]
		total_w = float(built["content"])
		overflow = bool(built["overflow"])
	else:
		widths = _widths(block, cols.size())
	var pinned := int(block.get("pinned", 0))
	var head_index := rows.size()
	rows.append({
		"k": "thead", "rect": Rect2(0.0, y, width, HEADER_ROW), "cols": cols,
		"widths": widths, "text_cols": block.get("text_cols", [1]), "index": -1,
		"sticky": true, "abs": fixed, "pinned": pinned, "overflow": overflow,
		"content_w": total_w,
		"hscroll_max": maxf(total_w - width, 0.0) if overflow else 0.0,
	})
	y += HEADER_ROW
	var table_rows: Array = block.get("rows", [])
	for i in range(table_rows.size()):
		var tr: Dictionary = table_rows[i]
		rows.append({
			"k": "trow", "rect": Rect2(0.0, y, width, row_h), "cells": tr.get("cells", []),
			"widths": widths, "cols": cols, "target": tr.get("target", {}),
			"accent": str(tr.get("accent", "")), "index": i,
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
			"content_w": total_w, "view_w": width,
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
	return (rect.size.x - 6.0) * float(widths[index])


static func cell_start(row: Dictionary, index: int, rect: Rect2) -> float:
	var widths: Array = row["widths"]
	if bool(row.get("abs", false)):
		var x := rect.position.x
		for i in range(mini(index, widths.size())):
			x += float(widths[i])
		if index >= int(row.get("pinned", 0)):
			x -= float(row.get("scroll_x", 0.0))
		return x
	var inner: float = rect.size.x - 6.0
	var x2: float = rect.position.x + 6.0
	for i in range(mini(index, widths.size())):
		x2 += inner * float(widths[i])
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
