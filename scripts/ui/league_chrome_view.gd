class_name LeagueChromeView
extends Control

var _fills: WikiNodePool
var _panels: WikiNodePool
var _labels: WikiNodePool
var _f := 0
var _p := 0
var _l := 0


func _init() -> void:
	name = "Chrome"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	theme = UiTheme.theme()
	_fills = WikiNodePool.new(self, "", WikiNodePool.Kind.RECT)
	_panels = WikiNodePool.new(self, "", WikiNodePool.Kind.PANEL)
	_labels = WikiNodePool.new(self, "", WikiNodePool.Kind.LABEL)


func begin() -> void:
	_f = 0
	_p = 0
	_l = 0


func end() -> void:
	_fills.hide_from(_f)
	_panels.hide_from(_p)
	_labels.hide_from(_l)


func rect(area: Rect2, colour: Color) -> void:
	var node := _fills.take(_f) as ColorRect
	_f += 1
	node.color = colour
	node.position = area.position
	node.size = area.size
	node.visible = true


func panel(area: Rect2, fill: Color, radius: int = 0, border: Color = Color(0, 0, 0, 0),
		width: int = 0) -> void:
	var node := _panels.take(_p) as Panel
	_p += 1
	node.position = area.position
	node.size = area.size
	WikiText.style_panel(node, fill, radius, border, width)
	node.visible = true


func text(baseline: Vector2, s: String, size: int, colour: Color, font: Font) -> void:
	var node := _labels.take(_l) as Label
	_l += 1
	node.text = s
	node.add_theme_font_override("font", font if font != null else UiTheme.medium())
	var px := UiTypography.resolve(size)
	node.add_theme_font_size_override("font_size", px)
	var role := UiTypography.role_at(px)
	if role == &"":
		node.remove_meta(&"typography_role")
	else:
		node.set_meta(&"typography_role", role)
	node.add_theme_color_override("font_color", colour)
	WikiText.place(node, baseline)
	node.visible = true


func text_center(center_x: float, baseline_y: float, s: String, size: int, colour: Color,
		font: Font) -> void:
	var f: Font = font if font != null else UiTheme.medium()
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.resolve(size)).x
	text(Vector2(center_x - w * 0.5, baseline_y), s, size, colour, f)


func text_right(right_x: float, baseline_y: float, s: String, size: int, colour: Color,
		font: Font) -> void:
	var f: Font = font if font != null else UiTheme.medium()
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.resolve(size)).x
	text(Vector2(right_x - w, baseline_y), s, size, colour, f)
