class_name WikiRow
extends Control


var kind := ""
var followed := {}
var content_epoch := -1
var hovered := false
var row: Dictionary = {}

var _nodes: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func clear() -> void:
	WikiText.clear(self)
	_nodes.clear()


func show_row(row: Dictionary, hovered: bool) -> void:
	kind = str(row["k"])
	clear()
	match kind:
		"section":
			_section(row)
		"note":
			_note(row)
		"kv":
			_kv(row)
		"bar":
			_bar(row)
		"spark":
			_spark(row)
		"curve":
			_curve(row)
		"chip":
			_chip(row, hovered)
		"thead":
			_thead(row)
		"trow":
			_trow(row, hovered)
		"gridrow":
			_gridrow(row)
		"door":
			_door(row, hovered)


func _text(node_name: String, px: int, bold: bool, ink: Color, text: String,
		baseline: Vector2, room: float) -> void:
	var label := WikiText.label(self, node_name, px, bold, ink)
	WikiText.fill(label, text, baseline, room)
	_nodes.append(label)


func _text_right(node_name: String, px: int, bold: bool, ink: Color, text: String,
		right_x: float, baseline: float) -> void:
	var label := WikiText.label(self, node_name, px, bold, ink)
	WikiText.right(label, text, right_x, baseline)
	_nodes.append(label)


func _section(row: Dictionary) -> void:
	var h: float = WikiBody.SECTION_COMPACT_H if size.y <= WikiBody.SECTION_COMPACT_H \
		else WikiBody.SECTION_H
	var accent := WikiText.block(self, "Accent", UiTheme.color(&"gold"),
		Vector2(0.0, h * 0.4), Vector2(3.0, 12.0))
	_nodes.append(accent)
	_text("Label", 11, true, UiTheme.color(&"dim"), str(row["text"]),
		Vector2(12.0, h * 0.74), size.x - 12.0)
	var line := WikiText.block(self, "Rule", Color(1, 1, 1, 0.07),
		Vector2(0.0, h - 2.0), Vector2(size.x, 1.0))
	_nodes.append(line)


func _note(row: Dictionary) -> void:
	var text := str(row["text"])
	if text.length() > 130:
		text = text.substr(0, 129) + "…"
	_text("Label", 10, false, UiTheme.color(&"dim"), text, Vector2(0.0, 16.0), size.x)


func _kv(row: Dictionary) -> void:
	var items: Array = row["items"]
	var cols := int(row["cols"])
	var cw: float = size.x / float(maxi(cols, 1))
	for i in range(items.size()):
		var item: Array = items[i]
		var x: float = cw * float(i)
		var big: bool = item.size() > 2 and bool(item[2])
		_text("Key%d" % i, 10, true, UiTheme.color(&"dim"), str(item[0]),
			Vector2(x, 12.0), cw - 4.0)
		_text("Val%d" % i, 17 if big else 13, true, UiTheme.color(&"text"), str(item[1]),
			Vector2(x, 28.0), cw - 4.0)


func _bar(row: Dictionary) -> void:
	var label := str(row["label"])
	var value := clampf(float(row["value"]), 0.0, 1.0)
	_text("Label", 10, true, UiTheme.color(&"dim"), label, Vector2(0.0, 16.0), minf(150.0, size.x))
	var bar_x: float = minf(150.0, size.x * 0.30)
	var bar_w: float = maxf(size.x - bar_x - 46.0, 1.0)
	_nodes.append(WikiText.block(self, "Track", Color(1, 1, 1, 0.07),
		Vector2(bar_x, 8.0), Vector2(bar_w, 6.0)))
	_nodes.append(WikiText.block(self, "Fill", _spark_fill(),
		Vector2(bar_x, 8.0), Vector2(bar_w * value, 6.0)))
	_text_right("Value", 12, true, UiTheme.color(&"text"), str(int(round(value * 100.0))),
		bar_x + bar_w + 8.0, 16.0)


func _spark(row: Dictionary) -> void:
	var points: Array = row.get("points", [])
	var clubs: int = maxi(int(row.get("clubs", 0)), 2)
	if points.size() < 2:
		return
	var dim := UiTheme.color(&"dim")
	_text("Best", 9, true, dim, "BEST " + PreMatchCopy.place(int(row.get("best", 0))),
		Vector2(0.0, 12.0), size.x * 0.5)
	_text_right("Worst", 9, true, dim, "WORST " + PreMatchCopy.place(int(row.get("worst", 0))),
		size.x, 12.0)
	var plot := Rect2(22.0, 24.0, maxf(size.x - 22.0 - 48.0, 20.0), maxf(size.y - 36.0, 12.0))
	_text("Top", 10, true, dim, "1", Vector2(0.0, plot.position.y + 8.0), 20.0)
	_text("Bottom", 10, true, dim, str(clubs), Vector2(0.0, plot.end.y), 20.0)
	_nodes.append(WikiText.segment(self, "T1", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.position.y), Vector2(plot.end.x, plot.position.y), 1.0))
	_nodes.append(WikiText.segment(self, "T2", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), 1.0))
	var accent := Color(str(row.get("accent", ""))) if str(row.get("accent", "")) != "" \
		else _spark_fill()
	var laid: Array = []
	for i in range(points.size()):
		var position: int = clampi(int((points[i] as Dictionary).get("position", 1)), 1, clubs)
		var x: float = plot.position.x + plot.size.x * float(i) / float(points.size() - 1)
		var y: float = plot.position.y + plot.size.y * float(position - 1) / float(clubs - 1)
		laid.append(Vector2(x, y))
	for i in range(1, laid.size()):
		_nodes.append(WikiText.segment(self, "Seg%d" % i, accent, laid[i - 1], laid[i], 2.0))
	for i in range(laid.size() - 1):
		_nodes.append(WikiText.dot(self, "Pt%d" % i, accent, laid[i], 2.0))
	var end: Vector2 = laid[laid.size() - 1]
	_nodes.append(WikiText.dot(self, "End", UiTheme.color(&"gold"), end, 4.0))
	_nodes.append(WikiText.dot(self, "EndInk", Color(0.02, 0.03, 0.04), end, 1.8))
	_text("Place", 12, true, UiTheme.color(&"gold"),
		PreMatchCopy.place(int(row.get("place", 0))),
		Vector2(plot.end.x + 10.0, clampf(end.y + 4.0, plot.position.y + 10.0, plot.end.y)), 40.0)


func _curve(row: Dictionary) -> void:
	var dim := UiTheme.color(&"dim")
	var accent := Color(str(row.get("accent", ""))) if str(row.get("accent", "")) != "" \
		else _spark_fill()
	var y_min := int(row.get("y_min", 0))
	var y_max := maxi(int(row.get("y_max", 100)), y_min + 1)
	var age_min := float(row.get("age_min", 16.0))
	var age_max := maxf(float(row.get("age_max", 38.0)), age_min + 1.0)
	var plot := Rect2(30.0, 22.0, maxf(size.x - 30.0 - 14.0, 20.0), maxf(size.y - 22.0 - 22.0, 12.0))
	_text("Top", 10, true, dim, str(y_max), Vector2(0.0, plot.position.y + 8.0), 26.0)
	_text("Bottom", 10, true, dim, str(y_min), Vector2(0.0, plot.end.y), 26.0)
	_nodes.append(WikiText.segment(self, "T1", Color(1, 1, 1, 0.05),
		plot.position, Vector2(plot.end.x, plot.position.y), 1.0))
	_nodes.append(WikiText.segment(self, "T2", Color(1, 1, 1, 0.05),
		Vector2(plot.position.x, plot.end.y), plot.end, 1.0))
	_text("AgeLo", 9, true, dim, "%d" % int(age_min), Vector2(plot.position.x, size.y - 14.0),
		30.0)
	_text_right("AgeHi", 9, true, dim, "%d" % int(age_max), plot.end.x, size.y - 14.0)
	if float(row.get("peak", 0.0)) > 0.0:
		var peak_x: float = plot.position.x + plot.size.x \
			* clampf((float(row["peak"]) - age_min) / (age_max - age_min), 0.0, 1.0)
		_nodes.append(WikiText.segment(self, "PeakTick", Color(1, 1, 1, 0.10),
			Vector2(peak_x, plot.position.y), Vector2(peak_x, plot.end.y), 1.0))
		_text("Peak", 9, true, dim, "PEAK", Vector2(peak_x + 3.0, plot.position.y + 9.0), 40.0)
	for series in [["history", false], ["projection", true]]:
		var points: Array = row.get(series[0], [])
		var dashed := bool(series[1])
		if points.size() < 2:
			continue
		var ink: Color = accent if not dashed else Color(accent.r, accent.g, accent.b, 0.55)
		var laid: Array = []
		for point in points:
			var pd: Dictionary = point
			var px: float = plot.position.x + plot.size.x * clampf(
				(float(pd.get("age", age_min)) - age_min) / (age_max - age_min), 0.0, 1.0)
			var py: float = plot.position.y + plot.size.y * (1.0 - clampf(
				float(int(pd.get("ovr", 0)) - y_min) / float(y_max - y_min), 0.0, 1.0))
			laid.append(Vector2(px, py))
		for i in range(1, laid.size()):
			if dashed and i % 2 == 0:
				continue
			_nodes.append(WikiText.segment(self, "%s%d" % [str(series[0]), i], ink,
				laid[i - 1], laid[i], 2.0))
	var current: Array = row.get("current", [])
	if current.size() == 2:
		var cx: float = plot.position.x + plot.size.x * clampf(
			(float(current[0]) - age_min) / (age_max - age_min), 0.0, 1.0)
		var cy: float = plot.position.y + plot.size.y * (1.0 - clampf(
			float(int(current[1]) - y_min) / float(y_max - y_min), 0.0, 1.0))
		var centre := Vector2(cx, cy)
		_nodes.append(WikiText.dot(self, "Now", UiTheme.color(&"gold"), centre, 4.0))
		_nodes.append(WikiText.dot(self, "NowInk", Color(0.02, 0.03, 0.04), centre, 1.8))
		_text("NowLabel", 11, true, UiTheme.color(&"gold"), str(int(current[1])),
			Vector2(cx + 7.0, cy + 4.0), 34.0)
	var label := str(row.get("label", ""))
	if label != "":
		_text("CurveNote", 9, true, dim, label, Vector2(plot.position.x,
			plot.position.y + 10.0), plot.size.x)


func _chip(row: Dictionary, hovered: bool) -> void:
	var accent := Color(str(row["accent"])) if str(row["accent"]) != "" else Color(0.35, 0.45, 0.5)
	var bg := _chip_bg(hovered)
	_nodes.append(WikiText.block(self, "Bg", bg, Vector2.ZERO, size))
	_nodes.append(WikiText.block(self, "Stripe", accent, Vector2.ZERO, Vector2(4.0, size.y)))
	var chip_id := str((row.get("target", {}) as Dictionary).get("id", ""))
	var ink: Color = UiTheme.color(&"gold") if followed.has(chip_id) else UiTheme.color(&"text")
	var tex: Texture2D = row.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(self, 0, Vector2(10.0, (size.y - 12.0) * 0.5),
		12.0, tex)
	EntityLabel.settle_flags(self, 1 if tex != null else 0)
	var shown := WikiChrome.fit(UiTheme.bold(), str(row["text"]), 13, size.x - 22.0 - lead)
	_text("Label", 13, true, ink, shown, Vector2(14.0 + lead, 19.0), size.x - 22.0 - lead)


func _thead(row: Dictionary) -> void:
	var cols: Array = row["cols"]
	var widths: Array = row["widths"]
	var text_cols: Array = row["text_cols"]
	var x := 0.0
	var ink := Color(0.62, 0.72, 0.78)
	for i in range(cols.size()):
		var cw: float = size.x * float(widths[i])
		if text_cols.has(i) or i == 0:
			_text("Col%d" % i, 10, true, ink, str(cols[i]), Vector2(x, 15.0), cw - 2.0)
		else:
			_text_right("Col%d" % i, 10, true, ink, str(cols[i]), x + cw - 8.0, 15.0)
		x += cw
	_nodes.append(WikiText.block(self, "Rule", Color(1, 1, 1, 0.10), Vector2(0.0, size.y),
		Vector2(size.x, 1.0)))


func _trow(row: Dictionary, hovered: bool) -> void:
	if hovered:
		_nodes.append(WikiText.block(self, "Hover",
			_chip_bg(0.75), Vector2.ZERO, size))
	elif int(row.get("index", 0)) % 2 == 1:
		_nodes.append(WikiText.block(self, "Stripe", Color(1, 1, 1, 0.022),
			Vector2.ZERO, size))
	var accent := str(row.get("accent", ""))
	if accent != "":
		_nodes.append(WikiText.block(self, "Accent", Color(accent),
			Vector2(0.0, 3.0), Vector2(2.0, size.y - 6.0)))
	var widths: Array = row["widths"]
	var cells: Array = row["cells"]
	var text_cols: Array = row.get("text_cols", [1])
	var mark := int(row.get("club_cell", -1))
	var marked := mark >= 0 and followed.has(
		str((row.get("target", {}) as Dictionary).get("id", "")))
	var x := 6.0
	var baseline := _row_baseline()
	for i in range(cells.size()):
		var cw: float = (size.x - 6.0) * float(widths[i])
		var ink: Color = UiTheme.color(&"gold") if marked and i == mark \
			else UiTheme.color(&"text")
		var right: bool = not text_cols.has(i) and i != 0
		if right:
			_text_right("Cell%d" % i, 11, i == cells.size() - 1, ink, str(cells[i]),
				x + cw - 8.0, baseline)
		else:
			var lead := 0.0
			if i == mark:
				var target: Dictionary = row.get("target", {})
				if str(target.get("page", "")) == WikiModel.TEAM:
					lead = EntityLabel.flag_at(self, 0, Vector2(x,
						size.y * 0.5 - 6.0), 12.0,
						EntityLabel.club_flag(str(target.get("id", ""))))
			var bold_cell: bool = i == 1 and cells.size() >= 4
			var font: Font = UiTheme.bold() if bold_cell else UiTheme.medium()
			var shown := WikiText.fit(font, str(cells[i]), 11, cw - 8.0 - lead)
			_text("Cell%d" % i, 11, bold_cell, ink, shown, Vector2(x + lead, baseline),
				cw - 8.0 - lead)
		x += cw
	var action: Dictionary = row.get("action", {})
	if not action.is_empty():
		_action_badge(action)
	_nodes.append(WikiText.block(self, "Rule", Color(1, 1, 1, 0.05),
		Vector2(0.0, size.y), Vector2(size.x, 1.0)))


func _action_badge(action: Dictionary) -> void:
	var text := str(action.get("text", ""))
	if text == "":
		return
	var enabled := bool(action.get("enabled", false))
	var accent := Color(str(action.get("accent", ""))) if str(action.get("accent", "")) != "" \
		else _spark_fill()
	var ink: Color = accent if enabled else UiTheme.color(&"dim")
	var pad := 6.0
	var font := UiTheme.bold()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x + pad * 2.0
	var h: float = minf(size.y - 10.0, 26.0)
	var box := Rect2(size.x - w - 8.0, (size.y - h) * 0.5, w, h)
	if enabled:
		_nodes.append(WikiText.panel(self, "ActionBg", Color(accent.r, accent.g, accent.b, 0.16),
			box.position, box.size, 6, Color(accent.r, accent.g, accent.b, 0.5), 1))
	_text("Action", 10, true, ink, text, Vector2(box.position.x + pad,
		box.position.y + h * 0.5 + 4.0), w)


func _gridrow(row: Dictionary) -> void:
	var groups: Array = row.get("groups", [])
	var cols: int = maxi(int(row.get("cols", 3)), 1)
	var row_h: float = float(row.get("row_h", WikiBody.GRID_ROW))
	var cell_w: float = size.x / float(cols)
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var x: float = cell_w * float(i)
		var right: float = x + cell_w - 10.0
		_text("Group%d" % i, 9, true, WikiChrome.GOLD, str(group.get("title", "")),
			Vector2(x, 14.0), cell_w - 10.0)
		_nodes.append(WikiText.segment(self, "Rule%d" % i, Color(1, 1, 1, 0.08),
			Vector2(x, 18.0), Vector2(right, 18.0), 1.0))
		var cells: Array = group.get("cells", [])
		for j in range(cells.size()):
			var cell: Array = cells[j]
			var y: float = WikiBody.GRID_HEAD + row_h * float(j) + 1.0
			_text("GKey%d_%d" % [i, j], 10, true, Color(0.62, 0.72, 0.78), str(cell[0]),
				Vector2(x, y + row_h * 0.66), cell_w - 14.0)
			_text_right("GVal%d_%d" % [i, j], 12, true, UiTheme.color(&"text"), str(cell[1]),
				right, y + row_h * 0.66)


func _door(row: Dictionary, hovered: bool) -> void:
	var accent := Color(str(row.get("accent", ""))) if str(row.get("accent", "")) != "" \
		else WikiChrome.GOLD
	var on := bool(row.get("on", false))
	if on:
		_nodes.append(WikiText.panel(self, "Fill", Color(accent, 0.16), Vector2.ZERO, size, 0,
			Color(accent, 0.55), 1))
	else:
		_nodes.append(WikiText.panel(self, "Fill",
			_chip_bg(hovered), Vector2.ZERO,
			size, 0, Color(1, 1, 1, 0.07), 1))
	var ink: Color = accent if on or hovered else Color(0.62, 0.71, 0.76)
	var font: Font = UiTheme.bold()
	var text := str(row.get("text", ""))
	var w: float = WikiText.width(font, text, 11)
	_text("Label", 11, true, ink, text,
		Vector2((size.x - w) * 0.5, size.y * 0.66), size.x)


func _row_baseline() -> float:
	if size.y > 30.0:
		return size.y * 0.5 + 4.0
	return 16.0


func _spark_fill() -> Color:
	return UiTheme.color(&"uecl")


func _chip_bg(dim: Variant) -> Color:
	var base := UiTheme.color(&"panel_light")
	if dim is bool:
		return Color(base.r, base.g, base.b, 1.0 if dim else 0.95)
	return Color(base.r, base.g, base.b, float(dim))

