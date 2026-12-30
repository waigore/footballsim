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
const GRID_HEAD := 20.0
const GRID_ROW := 26.0
const GRID_COMPACT_ROW := 22.0
const GRID_CARD_PAD := 8.0
const GRID_CARD_RULE := 1.0
const GRID_CARD_GAP := 8.0
const GRID_LINE_GAP := 12.0
const DOOR_H := 34.0
const TAP_ROW_H := 49.0
const NOTE_TOP := 4.0
const NOTE_LINE_H := 14.0
const NOTE_BOTTOM := 6.0
const KV_LABEL_H := 16.0
const KV_VALUE_LINE := 24.0
const KV_DESC_LINE := 14.0
const KV_BOTTOM := 8.0
const KV_LABEL_BASE := 10.0
const KV_VALUE_BASE := 30.0
const FACT_LABEL_H := 15.0
const FACT_VALUE_LINE := 17.0
const FACT_LABEL_SHARE := 0.32
const FACT_BOTTOM := 4.0


static func build(blocks: Array, width: float, compact: bool = false,
		touch: bool = false, open_slot: String = "",
		open_stat: String = "") -> Dictionary:
	if WikiAttrsLayout.has_lanes(blocks):
		return WikiAttrsLayout.build(blocks, width, compact, touch, open_slot, open_stat)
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
		y = _append_block(rows, block, width, compact, row_h, y, touch, open_slot, open_stat)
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
		compact: bool, row_h: float, y: float, touch: bool = false,
		open_slot: String = "", open_stat: String = "") -> float:
	match str(block.get("k", "")):
		"section":
			return _append_section(rows, block, width, compact, y)
		"note":
			return _append_note(rows, block, width, y)
		"kv":
			return _append_kv(rows, block, width, compact, y, open_stat)
		"facts":
			return _append_facts(rows, block, width, compact, y)
		"bars":
			return _append_bars(rows, block, width, compact, y, touch, open_slot, open_stat)
		"grid":
			return _append_grid(rows, block, width, compact, y, touch, open_stat)
		"statcard":
			return WikiStatBlock.append_card(rows, block, width, compact, touch, y)
		"radar":
			return _append_radar(rows, block, width, y)
		"radarlegend":
			return _append_radarlegend(rows, block, width, y)
		"door":
			return _append_door(rows, block, width, y, touch)
		"spark":
			return _append_spark(rows, block, width, compact, y)
		"curve":
			return _append_curve(rows, block, width, compact, y)
		"chips":
			return _append_chips(rows, block, width, compact, y)
		"table":
			return WikiTableLayout.append_table(rows, block, width, row_h, y, touch)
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
		compact: bool, y: float, open_stat: String = "") -> float:
	var stack := compact and bool(block.get("stack_compact", false))
	var cols: int = 1 if stack else ResponsiveGrid.columns(width)
	var gutter := ResponsiveGrid.GUTTER
	var cell_w: float = ResponsiveGrid.cell_width(width, cols, gutter)
	var wrap := bool(block.get("wrap", false))
	var items: Array = block.get("items", [])
	var lines := int(ceil(float(items.size()) / float(cols)))
	var card := bool(block.get("card", false))
	for line in range(lines):
		var slice: Array = items.slice(line * cols, mini((line + 1) * cols, items.size()))
		var h := KV_H
		for raw in slice:
			h = maxf(h, _kv_item_height(raw, cell_w, stack, wrap, open_stat))
		var cells: Array = []
		for i in range(slice.size()):
			var stat := WikiStatCues.kv_stat(slice[i])
			if stat.is_empty():
				continue
			cells.append({
				"rect": Rect2(ResponsiveGrid.cell_x(i, cols, cell_w, gutter, 0.0),
					0.0, cell_w, h), "stat": stat,
			})
		rows.append({"k": "kv", "rect": Rect2(0.0, y, width, h), "items": slice,
			"cols": cols, "gutter": gutter, "wrap": wrap, "stack": stack, "card": card,
			"card_first": card and line == 0, "card_last": card and line == lines - 1,
			"open_metric": open_stat, "stat_cells": cells})
		y += h
	return y


static func _kv_item_height(item: Variant, col_w: float, stack: bool,
		wrap: bool, open_stat: String = "") -> float:
	var parts: Array = item
	var label := str(parts[0])
	var value := str(parts[1])
	var big: bool = parts.size() > 2 and bool(parts[2])
	var desc := str(parts[3]) if parts.size() > 3 else ""
	var extra := WikiStatCues.kv_extra(item, col_w)
	var room := WikiStatCues.kv_value_room(item, col_w, open_stat)
	if stack:
		var title_lines := WikiWrap.lines(UiTheme.bold(), "%s · %s" % [label, value], 10, room)
		var title_desc_lines := WikiWrap.lines(UiTheme.medium(), desc, 10, col_w) \
			if desc != "" else 0
		return maxf(KV_H, float(title_lines) * KV_LABEL_H
			+ float(title_desc_lines) * KV_DESC_LINE + KV_BOTTOM) + extra
	var value_lines := 1
	if wrap:
		value_lines = WikiWrap.lines(UiTheme.bold(), value, 17 if big else 13, room)
	var desc_lines := 0
	if wrap and desc != "":
		desc_lines = WikiWrap.lines(UiTheme.medium(), desc, 10, col_w)
	return maxf(KV_H, KV_LABEL_H + float(value_lines) * KV_VALUE_LINE
		+ float(desc_lines) * KV_DESC_LINE + KV_BOTTOM) + extra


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


static func _append_bars(rows: Array, block: Dictionary, width: float, compact: bool,
		y: float, touch: bool = false, open_slot: String = "",
		open_stat: String = "") -> float:
	for raw in block.get("items", []):
		if raw is Dictionary:
			y = WikiBarLayout.append_bar(rows, WikiStatCues.prepare_bar(raw as Dictionary,
				open_stat), width, compact, touch, y, open_slot)
			var idx := rows.size() - 1
			if idx >= 0 and str((rows[idx] as Dictionary).get("k", "")) == "drawer":
				idx -= 1
			if idx >= 0:
				var cells := WikiStatCues.bar_cells(rows[idx] as Dictionary)
				if not cells.is_empty():
					(rows[idx] as Dictionary)["stat_cells"] = cells
			continue
		var row := WikiStatCues.plain_bar_row(raw as Array, width, touch, open_stat, y)
		rows.append(row)
		y += float((row["rect"] as Rect2).size.y)
	return y + 4.0


static func _append_grid(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float, touch: bool = false,
		open_stat: String = "") -> float:
	var max_cols: int = maxi(int(block.get("cols", ResponsiveGrid.MAX_COLS)), 1)
	var grid_cols: int = ResponsiveGrid.columns(width, ResponsiveGrid.MIN_COL_W, max_cols)
	var grid_row_h: float = GRID_COMPACT_ROW if compact else GRID_ROW
	if touch:
		grid_row_h = TAP_ROW_H
	var groups: Array = WikiStatCues.grid_groups(block.get("groups", []), open_stat)
	var lines := int(ceil(float(groups.size()) / float(maxi(grid_cols, 1))))
	for line in range(lines):
		var chunk: Array = groups.slice(line * grid_cols, mini((line + 1) * grid_cols, groups.size()))
		var deepest := 0
		for group in chunk:
			deepest = maxi(deepest, (group as Dictionary).get("cells", []).size())
		var h: float = GRID_CARD_PAD + GRID_HEAD + GRID_CARD_RULE + GRID_CARD_GAP + float(deepest) * grid_row_h
		rows.append({
			"k": "gridrow", "rect": Rect2(0.0, y, width, h), "groups": chunk,
			"cols": grid_cols, "rows": deepest, "row_h": grid_row_h,
			"stat_cells": WikiStatCues.grid_cells(chunk, grid_cols, grid_row_h, width),
		})
		y += h
		if line < lines - 1:
			y += GRID_LINE_GAP
	return y + 4.0


static func _append_door(rows: Array, block: Dictionary, width: float, y: float,
		touch: bool = false) -> float:
	var items: Array = block.get("items", [])
	var total := 0.0
	for raw in items:
		total += maxf(float((raw as Dictionary).get("weight", 1.0)), 0.0)
	if total <= 0.0:
		total = float(maxi(items.size(), 1))
	var h: float = maxf(DOOR_H, 44.0) if touch else DOOR_H
	var x := 0.0
	for i in range(items.size()):
		var door: Dictionary = items[i]
		var share: float = maxf(float(door.get("weight", 1.0)), 0.001) / total
		var door_w: float = width * share
		rows.append({
			"k": "door", "rect": Rect2(x, y, maxf(door_w - 8.0, 1.0), h),
			"text": str(door.get("text", "")), "id": str(door.get("id", "")),
			"accent": str(door.get("accent", "")), "on": bool(door.get("on", false)),
		})
		x += door_w
	return y + h


static func _append_radar(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var h: float = float(block.get("height", WikiAttrsLayout.RADAR_H))
	var row: Dictionary = block.duplicate(true)
	row["k"] = "radar"
	row["rect"] = Rect2(0.0, y, width, h)
	rows.append(row)
	return y + h


static func _append_radarlegend(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var legend: Array = block.get("legend", [])
	var x := 0.0
	var lines := 1
	for raw in legend:
		var label := str((raw as Dictionary).get("label", ""))
		var item_w: float = WikiText.width(UiTheme.bold(), label, 10) + 10.0 + 4.0 + 12.0
		if x > 0.0 and x + item_w > width:
			lines += 1
			x = 0.0
		x += item_w
	var h := maxf(float(lines) * 16.0 + 4.0, 20.0)
	rows.append({"k": "radarlegend", "rect": Rect2(0.0, y, width, h), "legend": legend})
	return y + h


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
	var cols: int = ResponsiveGrid.columns(width)
	var gap := ResponsiveGrid.GUTTER
	var cell_h: float = MINI_CURVE_COMPACT_H if compact else MINI_CURVE_H
	var cell_w: float = maxf(ResponsiveGrid.cell_width(width, cols, gap), 20.0)
	for i in range(blocks.size()):
		var col: int = i % cols
		var line := int(i / cols)
		var block: Dictionary = (blocks[i] as Dictionary).duplicate(true)
		block["k"] = "curve"
		block["mini"] = true
		block["rect"] = Rect2(ResponsiveGrid.cell_x(col, cols, cell_w, gap, 0.0),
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
