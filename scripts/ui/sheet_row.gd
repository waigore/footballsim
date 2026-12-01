class_name SheetRow
extends Panel

const RISE := 5.0

var body := true
var edge_width := 1

var _left: Label = null
var _right: Label = null


func _init() -> void:
	name = "Row"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_left = WikiText.label(self, "Left", 11, true, UiTheme.color(&"text"))
	_right = WikiText.label(self, "Right", 9, false, UiTheme.color(&"dim"))
	_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func show_row(rect: Rect2, left: String, right: String, style: Dictionary) -> void:
	position = rect.position
	size = rect.size
	visible = true
	body = bool(style.get("body", true))
	if body:
		_paint_body(style)
	else:
		remove_theme_stylebox_override("panel")
	_left.add_theme_font_override("font", UiTheme.bold() if bool(style.get("left_bold", true))
		else UiTheme.medium())
	_left.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(int(style.get("left_size", 11))))
	_left.add_theme_color_override("font_color", style.get("left_ink", UiTheme.color(&"text")))
	var left_x := float(style.get("left_inset", 12.0 if body else 0.0))
	WikiText.fill(_left, left, Vector2(left_x, rect.size.y * 0.5 + RISE), rect.size.x - left_x)
	_left.visible = left != ""
	_right.add_theme_font_override("font", UiTheme.bold() if bool(style.get("right_bold", false))
		else UiTheme.medium())
	_right.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(int(style.get("right_size", 9))))
	_right.add_theme_color_override("font_color", style.get("right_ink", UiTheme.color(&"dim")))
	var right_x: float = rect.size.x - float(style.get("right_inset", 12.0 if body else 0.0))
	WikiText.right(_right, right, right_x, rect.size.y * 0.5 + RISE)
	_right.visible = right != ""


func _paint_body(style: Dictionary) -> void:
	var fill: Color = style.get("fill", UiTheme.color(&"panel"))
	var edge: Color = style.get("edge", UiTheme.color(&"border"))
	var width: int = int(style.get("edge_width", edge_width))
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(style.get("radius", 6)))
	if width > 0:
		box.border_color = edge
		box.set_border_width_all(width)
	add_theme_stylebox_override("panel", box)
