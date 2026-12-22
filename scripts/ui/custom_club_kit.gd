class_name CustomClubKit
extends Control

var shirt := Color("#c8102e")
var shorts := Color.WHITE
var trim := Color.WHITE
var pattern := "solid"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(64.0, 72.0)


func show_kit(top: Color, bottom: Color, kind: String = "solid") -> void:
	shirt = top
	shorts = bottom
	trim = bottom if not Kits.clash(top, bottom) else Kits.ink(top)
	pattern = kind
	_rebuild()


static func top(box: Vector2) -> PackedVector2Array:
	var w := box.x
	var h := box.y
	return PackedVector2Array([Vector2(w * 0.32, 0), Vector2(w * 0.68, 0), Vector2(w, h * 0.16),
		Vector2(w * 0.9, h * 0.36), Vector2(w * 0.78, h * 0.3), Vector2(w * 0.78, h * 0.7),
		Vector2(w * 0.22, h * 0.7), Vector2(w * 0.22, h * 0.3), Vector2(w * 0.1, h * 0.36),
		Vector2(0, h * 0.16)])


static func bottom(box: Vector2) -> PackedVector2Array:
	var w := box.x
	var h := box.y
	return PackedVector2Array([Vector2(w * 0.22, h * 0.73), Vector2(w * 0.78, h * 0.73),
		Vector2(w * 0.8, h), Vector2(w * 0.54, h), Vector2(w * 0.5, h * 0.86),
		Vector2(w * 0.46, h), Vector2(w * 0.2, h)])


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild()


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var body := top(size)
	_piece(body, shirt)
	for band in CustomClubCrest.bands(pattern, size):
		for cut in Geometry2D.intersect_polygons(body, band):
			_piece(cut, trim)
	_piece(bottom(size), shorts)
	for outline in [body, bottom(size)]:
		var ring := Line2D.new()
		ring.name = "Ring%d" % get_child_count()
		ring.points = outline
		ring.closed = true
		ring.width = 1.5
		ring.default_color = UiTheme.color(&"ink")
		add_child(ring)


func _piece(points: PackedVector2Array, colour: Color) -> void:
	var poly := Polygon2D.new()
	poly.name = "Piece%d" % get_child_count()
	poly.polygon = points
	poly.color = colour
	add_child(poly)
