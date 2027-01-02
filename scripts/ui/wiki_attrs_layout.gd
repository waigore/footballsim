class_name WikiAttrsLayout
extends RefCounted


const SPLIT_W := 900.0
const LANE_GAP := 12.0
const RADAR_SHARE := 0.36
const RADAR_MIN := 320.0
const RADAR_MAX := 420.0
const BODY_MIN := 460.0
const RADAR_H := 320.0
const RADAR_STACK_H := 300.0


static func has_lanes(blocks: Array) -> bool:
	for raw in blocks:
		if str((raw as Dictionary).get("lane", "")) != "":
			return true
	return false


static func build(blocks: Array, width: float, compact: bool, touch: bool,
		open_slot: String = "", open_stat: String = "") -> Dictionary:
	var rows: Array = []
	var y: float = WikiBodyLayout.COMPACT_MARGIN if compact else WikiBodyLayout.MARGIN
	var gap: float = WikiBodyLayout.COMPACT_GAP if compact else WikiBodyLayout.GAP
	var row_h: float = 24.0 if compact else 22.0
	if touch:
		row_h = WikiBodyLayout.TAP_ROW_H
	var side := width >= SPLIT_W
	var radar_w: float = clampf(width * RADAR_SHARE, RADAR_MIN, RADAR_MAX)
	var body_w: float = maxf(width - radar_w - LANE_GAP, BODY_MIN)
	var index := 0
	while index < blocks.size():
		var block: Dictionary = blocks[index]
		if bool(block.get("compact_only", false)) and not compact:
			index += 1
			continue
		if str(block.get("lane", "")) == "":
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
				y = WikiChartLayout.append_curve_group(rows, group, width, compact, y)
				y += gap
				continue
			y = WikiBodyLayout.append_block(rows, block, width, compact, row_h, y, touch,
				open_slot, open_stat)
			y += gap
			index += 1
			continue
		var radar_blocks: Array = []
		var body_blocks: Array = []
		while index < blocks.size():
			var item: Dictionary = blocks[index]
			if str(item.get("lane", "")) == "":
				break
			if str(item.get("lane", "")) == "radar":
				radar_blocks.append(item)
			else:
				body_blocks.append(item)
			index += 1
		if side:
			y = _side(rows, radar_blocks, body_blocks, radar_w, body_w, compact, row_h, y,
				touch, open_slot, open_stat)
			y += gap
		else:
			for raw in radar_blocks:
				y = _stacked(rows, raw as Dictionary, width, compact, row_h, y, touch,
					open_slot, open_stat)
				y += gap
			for raw in body_blocks:
				y = WikiBodyLayout.append_block(rows, raw as Dictionary, width, compact,
					row_h, y, touch, open_slot, open_stat)
				y += gap
	var bottom := 0.0
	var hmax := 0.0
	for row in rows:
		var rect: Rect2 = row["rect"]
		bottom = maxf(bottom, rect.end.y)
		hmax = maxf(hmax, float((row as Dictionary).get("hscroll_max", 0.0)))
	return {"rows": rows, "height": bottom, "hscroll_max": hmax}


static func _stacked(rows: Array, block: Dictionary, width: float, compact: bool,
		row_h: float, y: float, touch: bool, open_slot: String = "",
		open_stat: String = "") -> float:
	var copy := block
	if str(block.get("k", "")) == "radar":
		copy = block.duplicate(true)
		copy["height"] = RADAR_STACK_H
	return WikiBodyLayout.append_block(rows, copy, width, compact, row_h, y, touch,
		open_slot, open_stat)


static func _side(rows: Array, radar_blocks: Array, body_blocks: Array, radar_w: float,
		body_w: float, compact: bool, row_h: float, y: float, touch: bool,
		open_slot: String = "", open_stat: String = "") -> float:
	var radar_rows := _lane(radar_blocks, radar_w, compact, row_h, y, touch, 0.0, open_slot,
		open_stat)
	var body_rows := _lane(body_blocks, body_w, compact, row_h, y, touch, radar_w + LANE_GAP,
		open_slot, open_stat)
	rows.append_array(radar_rows)
	rows.append_array(body_rows)
	var bottom := y
	for raw in radar_rows + body_rows:
		bottom = maxf(bottom, ((raw as Dictionary)["rect"] as Rect2).end.y)
	return bottom


static func _lane(blocks: Array, width: float, compact: bool, row_h: float, y: float,
		touch: bool, x_offset: float, open_slot: String = "",
		open_stat: String = "") -> Array:
	var out: Array = []
	var cursor := y
	var gap: float = WikiBodyLayout.COMPACT_GAP if compact else WikiBodyLayout.GAP
	for raw in blocks:
		cursor = WikiBodyLayout.append_block(out, raw as Dictionary, width, compact, row_h,
			cursor, touch, open_slot, open_stat)
		cursor += gap
	if x_offset != 0.0:
		for raw in out:
			var row: Dictionary = raw
			var rect: Rect2 = row["rect"]
			row["rect"] = Rect2(rect.position.x + x_offset, rect.position.y, rect.size.x,
				rect.size.y)
	return out
