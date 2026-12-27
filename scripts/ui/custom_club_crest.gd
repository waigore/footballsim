class_name CustomClubCrest
extends Control

const BANDS := 5

var primary := Color("#c8102e")
var second := Color.WHITE
var pattern := "solid"
var abbr := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(32.0, 36.0)


func show_club(club: Dictionary) -> void:
	var colours: Dictionary = club.get("colours", {})
	primary = Color.from_string(str(colours.get("primary", "")), Color("#c8102e"))
	second = Color.from_string(str(colours.get("shorts", "")), Color.WHITE)
	if Kits.clash(primary, second):
		second = Kits.ink(primary)
	pattern = str(colours.get("pattern", "solid"))
	abbr = str((club.get("identity", {}) as Dictionary).get("abbr", ""))
	_rebuild()


static func shield(box: Vector2) -> PackedVector2Array:
	var w := box.x
	var h := box.y
	return PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.52),
		Vector2(w * 0.82, h * 0.8), Vector2(w * 0.5, h), Vector2(w * 0.18, h * 0.8),
		Vector2(0, h * 0.52)])


static func bands(kind: String, box: Vector2) -> Array:
	var out: Array = []
	var w := box.x
	var h := box.y
	if kind == "halves":
		out.append(PackedVector2Array([Vector2(w * 0.5, 0), Vector2(w, 0), Vector2(w, h),
			Vector2(w * 0.5, h)]))
	elif kind == "stripes":
		for i in range(1, BANDS, 2):
			var x0 := w * float(i) / BANDS
			var x1 := w * float(i + 1) / BANDS
			out.append(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, h),
				Vector2(x0, h)]))
	elif kind == "hoops":
		for i in range(1, BANDS, 2):
			var y0 := h * float(i) / BANDS
			var y1 := h * float(i + 1) / BANDS
			out.append(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1),
				Vector2(0, y1)]))
	elif kind == "sash":
		var t := w * 0.22
		out.append(PackedVector2Array([Vector2(0, 0), Vector2(t, 0), Vector2(w, h - t),
			Vector2(w, h), Vector2(w - t, h), Vector2(0, t)]))
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild()


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var body := shield(size)
	_piece(body, primary)
	for band in bands(pattern, size):
		for cut in Geometry2D.intersect_polygons(body, band):
			_piece(cut, second)
	var ring := Line2D.new()
	ring.name = "Ring"
	ring.points = body
	ring.closed = true
	ring.width = 2.0
	ring.default_color = UiTheme.color(&"ink")
	add_child(ring)
	if abbr == "":
		return
	var px := int(clampf(size.x * 0.28, 9.0, 28.0))
	var plate := ColorRect.new()
	plate.name = "Plate"
	plate.color = Color(UiTheme.color(&"ink"), 0.72)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = Vector2(size.x * 0.12, size.y * 0.32)
	plate.size = Vector2(size.x * 0.76, float(px) + 8.0)
	add_child(plate)
	var label := Label.new()
	label.name = "Abbr"
	label.text = abbr
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", UiTheme.color(&"text"))
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	label.size = plate.size
	plate.add_child(label)


func _piece(points: PackedVector2Array, colour: Color) -> void:
	var poly := Polygon2D.new()
	poly.name = "Piece%d" % get_child_count()
	poly.polygon = points
	poly.color = colour
	add_child(poly)
