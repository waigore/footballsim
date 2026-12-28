class_name SheetRow
extends Panel


var body := true
var edge_width := 1

var _left: Label = null
var _right: Label = null
var _icon: TextureRect = null
var _mark: Panel = null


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
	var left_bold := bool(style.get("left_bold", true))
	_left.add_theme_font_override("font", UiTheme.bold() if left_bold else UiTheme.medium())
	var left_size := int(style.get("left_size", 11))
	_left.add_theme_font_size_override("font_size", ChromeDensity.read_size(left_size))
	_left.add_theme_color_override("font_color", style.get("left_ink", UiTheme.color(&"text")))
	var left_inset := float(style.get("left_inset", ChromeRhythm.INSET_X if body else 0.0))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), left_size)
	var mark_lead := _mark_at(rect, style, left_inset)
	var lead := _lead_in(style, rect, left_inset + mark_lead)
	_right.add_theme_font_override("font", UiTheme.bold() if bool(style.get("right_bold", false))
		else UiTheme.medium())
	var right_size := int(style.get("right_size", 9))
	_right.add_theme_font_size_override("font_size", ChromeDensity.read_size(right_size))
	_right.add_theme_color_override("font_color", style.get("right_ink", UiTheme.color(&"dim")))
	var right_x: float = rect.size.x - float(style.get("right_inset",
		ChromeRhythm.INSET_X if body else 0.0))
	WikiText.right(_right, right, right_x, base)
	_right.visible = right != ""
	var room := maxf(rect.size.x - lead - ChromeRhythm.INSET_X, 0.0)
	var shown := left
	if right != "":
		var right_w: float = ChromeRhythm.width(
			_right.get_theme_font("font"), right, right_size)
		room = maxf(right_x - right_w - ChromeRhythm.CLEAR - lead, 0.0)
		shown = ChromeRhythm.fit(left, _left.get_theme_font("font"), left_size, room)
	WikiText.fill(_left, shown, Vector2(lead, base), room)
	_left.visible = left != ""


func _mark_at(rect: Rect2, style: Dictionary, inset: float) -> float:
	var pickable := bool(style.get("pickable", false))
	if _mark == null and pickable:
		_mark = BoardPool.make_mark(self)
	if _mark == null:
		return 0.0
	_mark.visible = pickable
	if not pickable:
		return 0.0
	BoardPool.mark_at(_mark, Vector2(inset + BoardPool.MARK_SIZE * 0.5, rect.size.y * 0.5),
		bool(style.get("selected", false)))
	return BoardPool.MARK_SIZE + 6.0


func _lead_in(style: Dictionary, rect: Rect2, inset: float) -> float:
	var icon: Texture2D = style.get("icon", null) as Texture2D
	if icon == null:
		if _icon != null:
			_icon.visible = false
		return inset
	if _icon == null:
		_icon = TextureRect.new()
		_icon.name = "Icon"
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(_icon)
	var box := EntityLabel.icon_size(rect.size.y)
	_icon.texture = icon
	_icon.position = Vector2(inset, (rect.size.y - box.y) * 0.5)
	_icon.size = box
	_icon.visible = true
	return inset + box.x + 6.0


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
