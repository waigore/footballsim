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
const NOTE_INSET := 4.0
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


static func grid_head_h() -> float:
	return ChromeRhythm.pitch(GRID_HEAD, UiTheme.bold(), &"caption")


static func grid_row_height(compact: bool, touch: bool) -> float:
	var base: float = TAP_ROW_H if touch else (GRID_COMPACT_ROW if compact else GRID_ROW)
	var font: Font = UiTypography.font(&"body")
	var px: int = UiTypography.size(&"body")
	var line: float = maxf(font.get_height(px),
		font.get_ascent(px) + font.get_descent(px))
	return maxf(base, line + (ChromeRhythm.INSET_Y + 1.0) * 2.0)


static func grid_rows_top() -> float:
	return GRID_CARD_PAD + grid_head_h() + GRID_CARD_RULE + GRID_CARD_GAP


static func grid_head_baseline() -> float:
	return GRID_CARD_PAD + ChromeRhythm.row_baseline(grid_head_h(), UiTheme.bold(),
		&"caption")


static func grid_cell_baseline(row_h: float) -> float:
	return ChromeRhythm.row_baseline(row_h, UiTheme.medium(), &"body")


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
	row_h = WikiTableLayout.row_height(row_h)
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
			y = WikiChartLayout.append_curve_group(rows, group, width, compact, y)
			y += COMPACT_GAP if compact else GAP
			continue
		y = append_block(rows, block, width, compact, row_h, y, touch, open_slot, open_stat)
		y += COMPACT_GAP if compact else GAP
		index += 1
	var bottom := 0.0
	var hmax := 0.0
	for row in rows:
		var rect: Rect2 = row["rect"]
		bottom = maxf(bottom, rect.end.y)
		hmax = maxf(hmax, float((row as Dictionary).get("hscroll_max", 0.0)))
	return {"rows": rows, "height": bottom, "hscroll_max": hmax}


static func append_block(rows: Array, block: Dictionary, width: float,
		compact: bool, row_h: float, y: float, touch: bool = false,
		open_slot: String = "", open_stat: String = "") -> float:
	match str(block.get("k", "")):
		"section":
			return WikiBlockLayout.append_section(rows, block, width, compact, y, touch)
		"note":
			return WikiBlockLayout.append_note(rows, block, width, y)
		"kv":
			return WikiKvLayout.append_kv(rows, block, width, compact, y, open_stat)
		"facts":
			return WikiKvLayout.append_facts(rows, block, width, compact, y)
		"bars":
			return WikiBlockLayout.append_bars(rows, block, width, compact, y, touch,
				open_slot, open_stat)
		"grid":
			return WikiBlockLayout.append_grid(rows, block, width, compact, y, touch,
				open_stat)
		"statcard":
			return WikiStatBlock.append_card(rows, block, width, compact, touch, y)
		"radar":
			return WikiChartLayout.append_radar(rows, block, width, y)
		"radarlegend":
			return WikiChartLayout.append_radarlegend(rows, block, width, y)
		"door":
			return WikiBlockLayout.append_door(rows, block, width, y, touch)
		"spark":
			return WikiChartLayout.append_spark(rows, block, width, compact, y)
		"curve":
			return WikiChartLayout.append_curve(rows, block, width, compact, y)
		"chips":
			return WikiBlockLayout.append_chips(rows, block, width, compact, y)
		"table":
			return WikiTableLayout.append_table(rows, block, width, row_h, y, touch)
	return y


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
