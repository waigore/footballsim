class_name SheetRow
extends Panel


var body := true
var edge_width := 1
var lead_inset := 0.0
var trailing_inset := 0.0

var _left: Label = null
var _right: Label = null
var _sub_left: Label = null
var _sub_right: Label = null
var _icon: TextureRect = null
var _mark: Panel = null


func _init() -> void:
	name = "Row"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_left = WikiText.label(self, "Left", &"label", true, UiTheme.color(&"text"))
	_right = WikiText.label(self, "Right", &"caption", false, UiTheme.color(&"dim"))
	_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


static func _apply_style(label: Label, px: Variant, bold: bool, ink: Color) -> void:
	if px is StringName or px is String:
		UiTypography.apply(label, StringName(px))
	else:
		label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
		label.add_theme_font_size_override("font_size", UiTypography.resolve(px))
	label.add_theme_color_override("font_color", ink)


static func empty_panel_style() -> StyleBox:
	var box := UiTheme.style(&"Panel", &"empty")
	return box if box != null else StyleBoxEmpty.new()


func show_row(rect: Rect2, left: String, right: String, style: Dictionary) -> void:
	position = rect.position
	size = rect.size
	visible = true
	body = bool(style.get("body", true))
	if body:
		_paint_body(style)
	else:
		add_theme_stylebox_override("panel", empty_panel_style())
	var left_bold := bool(style.get("left_bold", true))
	var left_size: Variant = style.get("left_size", &"label")
	_apply_style(_left, left_size, left_bold,
		style.get("left_ink", UiTheme.color(&"text")))
	var left_font: Font = _left.get_theme_font("font")
	lead_inset = float(style.get("left_inset", ChromeRhythm.INSET_X if body else 0.0))
	var sub_left_text := str(style.get("sub_left", ""))
	var sub_right_text := str(style.get("sub_right", ""))
	var has_sub := sub_left_text != "" or sub_right_text != ""
	var sub_bold := bool(style.get("sub_bold", false))
	var sub_size: Variant = style.get("sub_size", &"caption")
	var sub_font: Font = UiTypography.font(StringName(sub_size)) \
		if sub_size is StringName or sub_size is String \
		else (UiTheme.bold() if sub_bold else UiTheme.medium())
	var base := 0.0
	var sub_base := 0.0
	if has_sub:
		var main_box := ChromeRhythm.box_h(left_font, left_size)
		var sub_box := ChromeRhythm.box_h(sub_font, sub_size)
		var wrap_sub := bool(style.get("sub_wrap", false))
		var top := ChromeRhythm.INSET_Y if wrap_sub \
			else maxf((rect.size.y - main_box - ChromeRhythm.CLEAR - sub_box) * 0.5,
				ChromeRhythm.INSET_Y)
		base = top + ChromeRhythm.ascent(left_font, left_size)
		sub_base = top + main_box + ChromeRhythm.CLEAR + ChromeRhythm.ascent(sub_font, sub_size)
	else:
		base = ChromeRhythm.row_baseline(rect.size.y, left_font, left_size)
	var mark_lead := _mark_at(rect, style, lead_inset)
	var lead := _lead_in(style, rect, lead_inset + mark_lead)
	var right_bold := bool(style.get("right_bold", false))
	var right_size: Variant = style.get("right_size", &"caption")
	_apply_style(_right, right_size, right_bold,
		style.get("right_ink", UiTheme.color(&"dim")))
	trailing_inset = float(style.get("right_inset", ChromeRhythm.INSET_X if body else 0.0))
	var right_x: float = rect.size.x - trailing_inset
	WikiText.right(_right, right, right_x, base)
	_right.visible = right != ""
	var right_w := 0.0
	if right != "":
		right_w = ChromeRhythm.width(_right.get_theme_font("font"), right, right_size)
	var room := maxf(right_x - right_w - lead
		- (ChromeRhythm.CLEAR if right != "" else 0.0), 0.0)
	var shown := ChromeRhythm.fit(left, _left.get_theme_font("font"), left_size, room)
	WikiText.fill(_left, shown, Vector2(lead, base), room)
	_left.visible = left != ""
	_place_sub(rect, style, lead, right_x, sub_base, sub_size, sub_bold, sub_font,
		sub_left_text, sub_right_text)


func _place_sub(rect: Rect2, style: Dictionary, lead: float, right_x: float,
		sub_base: float, sub_size: Variant, sub_bold: bool, sub_font: Font,
		left_text: String, right_text: String) -> void:
	if left_text == "" and right_text == "":
		if _sub_left != null:
			_sub_left.visible = false
		if _sub_right != null:
			_sub_right.visible = false
		return
	if _sub_left == null:
		_sub_left = WikiText.label(self, "SubLeft", sub_size, false, UiTheme.color(&"dim"))
	if _sub_right == null:
		_sub_right = WikiText.label(self, "SubRight", sub_size, false, UiTheme.color(&"dim"))
	_apply_style(_sub_left, sub_size, sub_bold, style.get("sub_left_ink",
		UiTheme.color(&"dim")))
	_apply_style(_sub_right, sub_size, sub_bold, style.get("sub_right_ink",
		UiTheme.color(&"dim")))
	var wrap := bool(style.get("sub_wrap", false))
	if wrap:
		var top := sub_base - ChromeRhythm.ascent(sub_font, sub_size)
		_sub_left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_sub_left.clip_text = false
		_sub_left.text = left_text
		_sub_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_sub_left.position = Vector2(lead, top)
		_sub_left.size = Vector2(maxf(right_x - lead, 1.0),
			maxf(rect.size.y - top - ChromeRhythm.INSET_Y, 1.0))
		_sub_left.visible = left_text != ""
		_sub_right.visible = false
		return
	_sub_left.autowrap_mode = TextServer.AUTOWRAP_OFF
	_sub_left.clip_text = true
	_sub_right.autowrap_mode = TextServer.AUTOWRAP_OFF
	_sub_right.clip_text = true
	var right_w := ChromeRhythm.width(sub_font, right_text, sub_size)
	var left_room := maxf(right_x - lead - right_w - ChromeRhythm.CLEAR, 0.0)
	var shown := ChromeRhythm.fit(left_text, sub_font, sub_size, left_room)
	WikiText.fill(_sub_left, shown, Vector2(lead, sub_base), left_room)
	_sub_left.visible = left_text != ""
	var fit_right := ChromeRhythm.fit(right_text, sub_font, sub_size, maxf(right_x - lead, 0.0))
	WikiText.right(_sub_right, fit_right, right_x, sub_base)
	_sub_right.visible = right_text != ""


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
