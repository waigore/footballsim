class_name WikiRowRadar
extends RefCounted


const ORDER := ["league", "squad", "compare", "you"]


static func paint(parent: Control, row: Dictionary, palette: Dictionary = {}) -> void:
	if str(row.get("k", "")) == "radarlegend":
		_legend(parent, row, palette)
		return
	var labels: Array = row.get("labels", [])
	var values: Array = row.get("values", [])
	var axes := labels.size()
	if axes < 3 or values.size() != axes:
		return
	var size := parent.size
	var radius: float = clampf(minf((size.x - 128.0) * 0.5, (size.y - 64.0) * 0.5),
		60.0, 120.0)
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var outer: Array = []
	for i in range(axes):
		outer.append(_vertex(centre, radius, i, axes, 100.0))
	for ring in range(1, 5):
		var ring_value := float(ring) * 25.0
		var pts: Array = []
		for i in range(axes):
			pts.append(_vertex(centre, radius, i, axes, ring_value))
		for i in range(axes):
			WikiText.segment(parent, "Ring%d_%d" % [ring, i], Color(1, 1, 1, 0.08),
				pts[i], pts[(i + 1) % axes], 1.0)
	for i in range(axes):
		WikiText.segment(parent, "Spoke%d" % i, Color(1, 1, 1, 0.10),
			centre, outer[i], 1.0)
	for raw in ORDER:
		var id := str(raw)
		var polygon := _polygon_of(row, id)
		if polygon.is_empty():
			continue
		_paint_polygon(parent, id, polygon.get("values", []), centre, radius, axes, palette)
	_axis_labels(parent, labels, values, centre, radius, axes)


static func _polygon_of(row: Dictionary, id: String) -> Dictionary:
	for raw in row.get("polygons", []):
		var polygon: Dictionary = raw
		if str(polygon.get("id", "")) == id:
			return polygon
	return {}


static func _vertex(centre: Vector2, radius: float, index: int, count: int,
		value: float) -> Vector2:
	var angle: float = -PI * 0.5 + TAU * float(index) / float(count)
	var reach: float = radius * clampf(value / 100.0, 0.0, 1.0)
	return centre + Vector2(cos(angle), sin(angle)) * reach


static func _ink(id: String, palette: Dictionary) -> Color:
	if id == "you":
		if bool(palette.get("themed", false)):
			return palette.get("bar", UiTheme.color(&"gold"))
		return UiTheme.color(&"gold")
	if id == "squad":
		return UiTheme.color(&"soft")
	if id == "league":
		return UiTheme.color(&"uecl")
	if id == "compare":
		return UiTheme.color(&"live")
	return UiTheme.color(&"text")


static func _fill_alpha(id: String) -> float:
	if id == "you":
		return 0.28
	if id == "squad":
		return 0.14
	if id == "league":
		return 0.12
	if id == "compare":
		return 0.16
	return 0.14


static func _outline_width(id: String) -> float:
	return 2.0 if id == "you" or id == "compare" else 1.5


static func _paint_polygon(parent: Control, id: String, values: Array, centre: Vector2,
		radius: float, axes: int, palette: Dictionary) -> void:
	if values.size() < axes:
		return
	var ink := _ink(id, palette)
	var pts := PackedVector2Array()
	for i in range(axes):
		pts.append(_vertex(centre, radius, i, axes, clampf(float(values[i]), 0.0, 100.0)))
	var fill := Polygon2D.new()
	fill.name = "Poly" + id
	fill.polygon = pts
	fill.color = Color(ink.r, ink.g, ink.b, _fill_alpha(id))
	parent.add_child(fill)
	var width := _outline_width(id)
	for i in range(axes):
		WikiText.segment(parent, "Edge%s_%d" % [id, i], ink, pts[i], pts[(i + 1) % axes],
			width)
	for i in range(axes):
		WikiText.dot(parent, "Dot%s_%d" % [id, i], ink, pts[i], 3.0)


static func _axis_labels(parent: Control, labels: Array, values: Array, centre: Vector2,
		radius: float, axes: int) -> void:
	var font: Font = UiTheme.bold()
	for i in range(axes):
		var text := str(labels[i])
		var value: float = float(values[i])
		var rounded := FCRatings.half_up(value)
		var number := str(rounded)
		var name_w: float = WikiText.width(font, text, &"caption")
		var value_w: float = WikiText.width(font, number, &"caption")
		var total := name_w + 4.0 + value_w
		var angle: float = -PI * 0.5 + TAU * float(i) / float(axes)
		var dir := Vector2(cos(angle), sin(angle))
		var anchor: Vector2 = centre + dir * (radius + 10.0)
		var x: float = anchor.x - total * 0.5
		if dir.x > 0.35:
			x = anchor.x
		elif dir.x < -0.35:
			x = anchor.x - total
		var y: float = anchor.y - 7.0
		if dir.y < -0.7:
			y = anchor.y - 14.0
		elif dir.y > 0.7:
			y = anchor.y
		x = clampf(x, 8.0, maxf(parent.size.x - 8.0 - total, 8.0))
		y = clampf(y, 8.0, maxf(parent.size.y - 8.0 - 14.0, 8.0))
		WikiRowPaint.text(parent, "AxisName%d" % i, &"caption", true, UiTheme.color(&"soft"),
			text, Vector2(x, y + 11.0), name_w + 4.0)
		WikiRowPaint.text(parent, "AxisValue%d" % i, &"caption", true,
			WikiRowPaint.band_colour(rounded), number, Vector2(x + name_w + 4.0, y + 11.0),
			value_w + 4.0)


static func _legend(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var x := 0.0
	var line_h: float = float(row.get("line_h", 16.0))
	var box: float = ChromeRhythm.box_h(UiTheme.bold(), &"caption")
	var y: float = maxf((parent.size.y - line_h) * 0.5, 0.0)
	var swatch := 10.0
	for raw in row.get("legend", []):
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		var label := str(item.get("label", ""))
		var w: float = WikiText.width(UiTheme.bold(), label, &"caption")
		if x > 0.0 and x + swatch + 4.0 + w > parent.size.x:
			x = 0.0
			y += line_h
		WikiText.block(parent, "Swatch" + id, _ink(id, palette),
			Vector2(x, y + (line_h - swatch) * 0.5), Vector2(swatch, swatch))
		WikiRowPaint.text(parent, "Legend" + id, &"caption", true, UiTheme.color(&"text"),
			label, Vector2(x + swatch + 4.0, y + (line_h - box) * 0.5
				+ ChromeRhythm.ascent(UiTheme.bold(), &"caption")), w + 4.0)
		x += swatch + 4.0 + w + 12.0
