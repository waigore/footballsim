class_name ResultMark
extends Control

const BOX := 10.0
const DOT := 5.0

var kind := ""
var own := false

var _shapes: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func show_event(event: Dictionary) -> void:
	kind = str(event.get("kind", ""))
	own = LeagueRoundup.is_own_goal(event)
	_rebuild()


func _rebuild() -> void:
	for shape in _shapes:
		(shape as Node).free()
	_shapes.clear()
	match kind:
		"goal", "own_goal":
			_dot(UiTheme.color(&"gold"), DOT)
			if own:
				_bar(Vector2(9.0, 1.4), UiTheme.color(&"ink"), 45.0)
		"yellow":
			_bar(Vector2(DOT, 8.4), UiTheme.color(&"gold"))
		"red":
			_bar(Vector2(DOT, 8.4), UiTheme.color(&"danger"))
		"injury":
			_bar(Vector2(2.4, 8.4), UiTheme.color(&"soft"))
			_bar(Vector2(8.4, 2.4), UiTheme.color(&"soft"))
		_:
			_dot(UiTheme.color(&"dim"), 4.4)


func _dot(colour: Color, diameter: float) -> void:
	var node := Panel.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(int(diameter))
	node.add_theme_stylebox_override("panel", box)
	node.size = Vector2(diameter, diameter)
	node.position = center_of(diameter)
	add_child(node)
	_shapes.append(node)


func _bar(extent: Vector2, colour: Color, degrees: float = 0.0) -> void:
	var node := ColorRect.new()
	node.color = colour
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.size = extent
	node.pivot_offset = extent * 0.5
	node.position = center_of(extent.x) + Vector2(0.0, (BOX - extent.y) * 0.5)
	node.rotation_degrees = degrees
	add_child(node)
	_shapes.append(node)


func center_of(width: float) -> Vector2:
	return Vector2((BOX - width) * 0.5, (BOX - width) * 0.5)
