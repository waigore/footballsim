class_name WikiChartLayout
extends RefCounted


static func spark_height(compact: bool) -> float:
	var base: float = WikiBodyLayout.SPARK_COMPACT_H if compact else WikiBodyLayout.SPARK_H
	var cap: float = ChromeRhythm.box_h(UiTheme.medium(), &"caption")
	var plot: float = base - 30.0 - 22.0
	return maxf(base, ChromeRhythm.INSET_Y * 2.0 + cap + 2.0 + cap + 2.0 + 2.0
		+ plot + 2.0 + cap)


static func curve_legend_line() -> float:
	return ChromeRhythm.pitch(15.0, UiTheme.bold(), &"caption", 3.0)


static func legend_line() -> float:
	return ChromeRhythm.pitch(16.0, UiTheme.bold(), &"caption", 4.0)


static func legend_height(lines: int) -> float:
	return maxf(float(lines) * legend_line() + 4.0, 20.0)


static func append_radar(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var h: float = float(block.get("height", WikiAttrsLayout.RADAR_H))
	var row: Dictionary = block.duplicate(true)
	row["k"] = "radar"
	row["rect"] = Rect2(0.0, y, width, h)
	rows.append(row)
	return y + h


static func append_radarlegend(rows: Array, block: Dictionary, width: float, y: float) -> float:
	var legend: Array = block.get("legend", [])
	var x := 0.0
	var lines := 1
	for raw in legend:
		var label := str((raw as Dictionary).get("label", ""))
		var item_w: float = WikiText.width(UiTheme.bold(), label, &"caption") + 10.0 + 4.0 + 12.0
		if x > 0.0 and x + item_w > width:
			lines += 1
			x = 0.0
		x += item_w
	var h: float = legend_height(lines)
	rows.append({"k": "radarlegend", "rect": Rect2(0.0, y, width, h), "legend": legend})
	return y + h


static func append_spark(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var h: float = spark_height(compact)
	rows.append({
		"k": "spark", "rect": Rect2(0.0, y, width, h), "points": block.get("points", []),
		"clubs": int(block.get("clubs", 0)), "place": int(block.get("place", 0)),
		"best": int(block.get("best", 0)), "worst": int(block.get("worst", 0)),
		"accent": str(block.get("accent", "")),
	})
	return y + h


static func append_curve(rows: Array, block: Dictionary, width: float,
		compact: bool, y: float) -> float:
	var h: float = WikiBodyLayout.CURVE_COMPACT_H if compact else WikiBodyLayout.CURVE_H
	rows.append({
		"k": "curve", "rect": Rect2(0.0, y, width, h),
		"history": block.get("history", []), "projection": block.get("projection", []),
		"y_min": int(block.get("y_min", 0)), "y_max": int(block.get("y_max", 100)),
		"age_min": float(block.get("age_min", 16.0)),
		"age_max": float(block.get("age_max", 38.0)),
		"current": block.get("current", []), "peak": float(block.get("peak", 0.0)),
		"potential": int(block.get("potential", 0)),
		"label": str(block.get("label", "")),
		"accent": str(block.get("accent", "")),
	})
	return y + h


static func append_curve_group(rows: Array, blocks: Array, width: float,
		compact: bool, y: float) -> float:
	var cols: int = ResponsiveGrid.columns(width)
	var gap := ResponsiveGrid.GUTTER
	var cell_h: float = WikiBodyLayout.MINI_CURVE_COMPACT_H if compact \
		else WikiBodyLayout.MINI_CURVE_H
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
