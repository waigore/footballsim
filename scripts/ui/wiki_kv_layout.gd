class_name WikiKvLayout
extends RefCounted


static func _box(font: Font, role: StringName) -> float:
	var px: int = UiTypography.size(role)
	return maxf(font.get_height(px), font.get_ascent(px) + font.get_descent(px))


static func _base_box(font: Font, role: StringName) -> float:
	var px: int = UiTypography.base_size(role)
	return maxf(font.get_height(px), font.get_ascent(px) + font.get_descent(px))


static func label_band() -> float:
	var font: Font = UiTheme.medium()
	return WikiBodyLayout.KV_LABEL_H * _box(font, &"caption") / _base_box(font, &"caption")


static func key_baseline() -> float:
	return label_band() - ChromeRhythm.descent(UiTheme.medium(), &"caption") \
		- ChromeRhythm.INSET_Y


static func value_role(big: bool) -> StringName:
	return &"subhead" if big else &"body"


static func value_line() -> float:
	return ChromeRhythm.pitch(WikiBodyLayout.KV_VALUE_LINE, UiTheme.bold(), &"body")


static func desc_line() -> float:
	return ChromeRhythm.pitch(WikiBodyLayout.KV_DESC_LINE, UiTheme.medium(), &"caption", 2.0)


static func value_baseline() -> float:
	return label_band() + ChromeRhythm.ascent(UiTheme.bold(), &"body") + 1.0


static func cue_baseline() -> float:
	return label_band() + value_line() \
		+ ChromeRhythm.ascent(UiTheme.medium(), &"caption")


static func append_kv(rows: Array, block: Dictionary, width: float, compact: bool,
		y: float, open_stat: String = "") -> float:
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
		var h := WikiBodyLayout.KV_H
		for raw in slice:
			h = maxf(h, _item_height(raw, cell_w, stack, wrap, open_stat))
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


static func _item_height(item: Variant, col_w: float, stack: bool,
		wrap: bool, open_stat: String = "") -> float:
	var parts: Array = item
	var label := str(parts[0])
	var value := str(parts[1])
	var big: bool = parts.size() > 2 and bool(parts[2])
	var desc := str(parts[3]) if parts.size() > 3 else ""
	var extra := WikiStatCues.kv_extra(item, col_w)
	var pad_x := WikiText.grow_pad(&"caption")
	var stat := WikiStatCues.kv_stat(item)
	var room := maxf(WikiStatCues.kv_value_room(item, col_w, open_stat) - pad_x, 1.0)
	if stat.is_empty() or col_w < WikiStatCues.NARROW_CELL:
		room = maxf(col_w - pad_x * 2.0, 1.0)
	var desc_room := maxf(col_w - pad_x * 2.0, 1.0)
	if stack:
		var title_lines := WikiWrap.lines(UiTheme.bold(), "%s · %s" % [label, value],
			&"caption", room)
		var title_desc_lines := WikiWrap.lines(UiTheme.medium(), desc, &"caption", desc_room) \
			if desc != "" else 0
		return maxf(WikiBodyLayout.KV_H, float(title_lines) * label_band()
			+ float(title_desc_lines) * desc_line()
			+ WikiBodyLayout.KV_BOTTOM) + extra
	var value_lines := 1
	if wrap:
		value_lines = WikiWrap.lines(UiTheme.bold(), value, value_role(big), room)
	var desc_lines := 0
	if wrap and desc != "":
		desc_lines = WikiWrap.lines(UiTheme.medium(), desc, &"caption", desc_room)
	return maxf(WikiBodyLayout.KV_H, label_band()
		+ float(value_lines) * value_line()
		+ float(desc_lines) * desc_line()
		+ WikiBodyLayout.KV_BOTTOM) + extra


static func fact_label_line() -> float:
	return ChromeRhythm.pitch(WikiBodyLayout.FACT_LABEL_H, UiTheme.bold(), &"caption", 3.0)


static func fact_value_line() -> float:
	return ChromeRhythm.pitch(WikiBodyLayout.FACT_VALUE_LINE, UiTheme.bold(), &"meta", 2.0)


static func append_facts(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var items: Array = block.get("items", [])
	var label_w: float = 0.0 if compact else width * WikiBodyLayout.FACT_LABEL_SHARE
	var value_w: float = width if compact else maxf(width - label_w - 8.0, 1.0)
	for raw in items:
		var item: Dictionary = raw
		var label := str(item.get("label", ""))
		var value := str(item.get("value", ""))
		var label_lines := WikiWrap.lines(UiTheme.bold(), label, &"caption",
			width if compact else maxf(label_w, 1.0))
		var value_lines := WikiWrap.lines(UiTheme.bold(), value, &"meta", value_w)
		var label_h := fact_label_line()
		var value_h := fact_value_line()
		var h := 0.0
		if compact:
			h = float(label_lines) * label_h + float(value_lines) * value_h \
				+ WikiBodyLayout.FACT_BOTTOM
		else:
			h = maxf(float(label_lines) * label_h, float(value_lines) * value_h) \
				+ WikiBodyLayout.FACT_BOTTOM
		rows.append({"k": "fact", "rect": Rect2(0.0, y, width, maxf(h, WikiBodyLayout.KV_H)),
			"label": label, "value": value, "stack": compact, "label_w": label_w})
		y += maxf(h, WikiBodyLayout.KV_H)
	return y
