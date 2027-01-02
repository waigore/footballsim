class_name WikiBlockLayout
extends RefCounted


const SECTION_ACTION_PAD := 8.0
const SECTION_ACTION_GAP := 12.0
const SECTION_ACTION_H := 24.0
const SECTION_LABEL_INSET := 12.0


static func append_section(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float, touch: bool = false) -> float:
	var role: StringName = &"label" if compact else &"section"
	var base: float = WikiBodyLayout.SECTION_COMPACT_H if compact else WikiBodyLayout.SECTION_H
	var h: float = ChromeRhythm.pitch(base, UiTheme.bold(), role)
	var action: Dictionary = block.get("action", {})
	var has_action := not action.is_empty() and str(action.get("id", "")) != ""
	if has_action:
		h = maxf(h, UiChrome.TAP_H if touch else SECTION_ACTION_H)
	var row := {"k": "section", "rect": Rect2(0.0, y, width, h),
		"text": str(block.get("text", "")), "heading_role": role}
	if has_action:
		_section_action(row, action, width, h, touch, role)
	rows.append(row)
	return y + h


static func _section_action(row: Dictionary, action: Dictionary, width: float,
		h: float, touch: bool, role: StringName) -> void:
	var font: Font = UiTheme.bold()
	var full := str(action.get("text", "? EXAMPLES"))
	var short := str(action.get("short", "?"))
	var min_w: float = UiChrome.TAP_H if touch else 0.0
	var action_px: int = UiTypography.size(&"caption")
	var heading_px: int = UiTypography.size(role)
	var full_w: float = maxf(WikiText.width(font, full, action_px)
		+ SECTION_ACTION_PAD * 2.0, min_w)
	var short_w: float = maxf(WikiText.width(font, short, action_px)
		+ SECTION_ACTION_PAD * 2.0, min_w)
	var heading_w: float = WikiText.width(font, str(row["text"]), heading_px)
	var room := width - SECTION_LABEL_INSET
	var shown := short
	var btn_w := short_w
	if heading_w + SECTION_ACTION_GAP + full_w <= room:
		shown = full
		btn_w = full_w
	var label_room: float = maxf(room - btn_w - SECTION_ACTION_GAP, 0.0)
	var btn_h: float = UiChrome.TAP_H if touch else SECTION_ACTION_H
	var rect := Rect2(width - SECTION_LABEL_INSET - btn_w, (h - btn_h) * 0.5, btn_w, btn_h)
	row["action"] = {"id": str(action.get("id", "")), "text": shown,
		"rect": rect, "touch": touch}
	row["label_room"] = label_room


static func note_line() -> float:
	return ChromeRhythm.pitch(WikiBodyLayout.NOTE_LINE_H, UiTheme.medium(), &"caption", 2.0)


static func append_note(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var text := str(block.get("text", ""))
	var room: float = maxf(width - WikiBodyLayout.NOTE_INSET * 2.0, 1.0)
	var count := WikiWrap.lines(UiTheme.medium(), text, &"caption", room)
	var h: float = maxf(WikiBodyLayout.NOTE_H, WikiBodyLayout.NOTE_TOP
		+ float(count) * note_line() + WikiBodyLayout.NOTE_BOTTOM)
	rows.append({"k": "note", "rect": Rect2(0.0, y, width, h), "text": text})
	return y + h


static func append_bars(rows: Array, block: Dictionary, width: float, compact: bool,
		y: float, touch: bool = false, open_slot: String = "",
		open_stat: String = "") -> float:
	var entries: Array = []
	var tagged: Array = []
	var plain: Array = []
	for raw in block.get("items", []):
		if raw is Dictionary:
			var item := WikiStatCues.prepare_bar(raw as Dictionary, open_stat)
			entries.append({"tagged": true, "item": item})
			tagged.append(item)
			continue
		var row := WikiStatCues.plain_bar_row(raw as Array, width, touch, open_stat, 0.0)
		entries.append({"tagged": false, "row": row})
		plain.append(row)
	var tagged_cols := WikiBarLayout.wide_cols(tagged)
	var plain_cols := WikiBarLayout.plain_cols(plain)
	for spec in entries:
		var entry: Dictionary = spec
		if bool(entry["tagged"]):
			y = WikiBarLayout.append_bar(rows, entry["item"] as Dictionary, width, compact,
				touch, y, open_slot)
			var idx := rows.size() - 1
			if idx >= 0 and str((rows[idx] as Dictionary).get("k", "")) == "drawer":
				idx -= 1
			if idx >= 0:
				var built: Dictionary = rows[idx]
				built["bar_cols"] = tagged_cols
				var cells := WikiStatCues.bar_cells(built)
				if not cells.is_empty():
					built["stat_cells"] = cells
			continue
		var plain_row: Dictionary = entry["row"]
		var h := float((plain_row["rect"] as Rect2).size.y)
		plain_row["rect"] = Rect2(0.0, y, width, h)
		if not plain_cols.is_empty():
			plain_row["bar_cols"] = plain_cols
		rows.append(plain_row)
		y += h
	return y + 4.0


static func append_grid(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float, touch: bool = false,
		open_stat: String = "") -> float:
	var max_cols: int = maxi(int(block.get("cols", ResponsiveGrid.MAX_COLS)), 1)
	var grid_cols: int = ResponsiveGrid.columns(width, ResponsiveGrid.MIN_COL_W, max_cols)
	var grid_row_h: float = WikiBodyLayout.grid_row_height(compact, touch)
	var groups: Array = WikiStatCues.grid_groups(block.get("groups", []), open_stat)
	var lines := int(ceil(float(groups.size()) / float(maxi(grid_cols, 1))))
	for line in range(lines):
		var chunk: Array = groups.slice(line * grid_cols, mini((line + 1) * grid_cols, groups.size()))
		var deepest := 0
		for group in chunk:
			deepest = maxi(deepest, (group as Dictionary).get("cells", []).size())
		var h: float = WikiBodyLayout.grid_rows_top() + float(deepest) * grid_row_h
		rows.append({
			"k": "gridrow", "rect": Rect2(0.0, y, width, h), "groups": chunk,
			"cols": grid_cols, "rows": deepest, "row_h": grid_row_h,
			"stat_cells": WikiStatCues.grid_cells(chunk, grid_cols, grid_row_h, width),
		})
		y += h
		if line < lines - 1:
			y += WikiBodyLayout.GRID_LINE_GAP
	return y + 4.0


static func append_door(rows: Array, block: Dictionary, width: float, y: float,
		touch: bool = false) -> float:
	var items: Array = block.get("items", [])
	var total := 0.0
	for raw in items:
		total += maxf(float((raw as Dictionary).get("weight", 1.0)), 0.0)
	if total <= 0.0:
		total = float(maxi(items.size(), 1))
	var h: float = maxf(WikiBodyLayout.DOOR_H, 44.0) if touch else WikiBodyLayout.DOOR_H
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


static func chip_height() -> float:
	return maxf(WikiBodyLayout.CHIP_H - 6.0,
		ChromeRhythm.box_h(UiTheme.medium(), &"body") + 8.0)


static func chip_pitch() -> float:
	return chip_height() + 6.0


static func chip_baseline(height: float) -> float:
	return ChromeRhythm.row_baseline(height, UiTheme.medium(), &"body")


static func append_chips(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var per := 4 if compact else 8
	var chips: Array = block.get("items", [])
	var chip_w := width / float(per)
	var pitch: float = chip_pitch()
	var chip_h: float = chip_height()
	for i in range(chips.size()):
		var line := int(i / per)
		var rect := Rect2(float(i % per) * chip_w, y + float(line) * pitch,
			chip_w - 8.0, chip_h)
		var chip: Dictionary = chips[i]
		rows.append({
			"k": "chip", "rect": rect, "text": str(chip.get("text", "")),
			"accent": str(chip.get("accent", "")), "target": chip.get("target", {}),
			"flag": chip.get("flag", null),
		})
	return y + pitch * float(ceil(float(chips.size()) / float(per)))
