class_name WikiChromeView
extends Control


var _fills: WikiNodePool
var _panels: WikiNodePool
var _labels: WikiNodePool
var _f := 0
var _p := 0
var _l := 0
var _g := 0
var _flags: Array = []
var _strip: WikiStripRow = null
var _cue_left: Label = null
var _cue_right: Label = null


func _init() -> void:
	_fills = WikiNodePool.new(self, "", WikiNodePool.Kind.RECT)
	_panels = WikiNodePool.new(self, "", WikiNodePool.Kind.PANEL)
	_labels = WikiNodePool.new(self, "", WikiNodePool.Kind.LABEL)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	_fills.take(0)
	_strip = WikiStripRow.new()
	_strip.name = "Strip"
	add_child(_strip)
	_cue_left = _strip_cue("StripCueLeft", "‹")
	_cue_right = _strip_cue("StripCueRight", "›")


func _strip_cue(node_name: String, glyph: String) -> Label:
	var label := WikiText.label(self, node_name, WikiPageStrip.SIZE, true,
		UiTheme.color(&"soft"))
	label.text = glyph
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.visible = false
	return label


func begin() -> void:
	_f = 0
	_p = 0
	_l = 0
	_g = 0
	_strip.visible = false
	_cue_left.visible = false
	_cue_right.visible = false


func end() -> void:
	_fills.hide_from(_f)
	_panels.hide_from(_p)
	_labels.hide_from(_l)
	BoardPool.hide_tail(_flags, _g)


func flag(rect: Rect2, tex: Texture2D) -> void:
	icon(rect, tex)


func icon(rect: Rect2, tex: Texture2D, tint: Color = Color.WHITE) -> void:
	if tex == null:
		return
	while _flags.size() <= _g:
		var node := TextureRect.new()
		node.name = "Flag%d" % _flags.size()
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(node)
		_flags.append(node)
	var shown := _flags[_g] as TextureRect
	_g += 1
	shown.texture = tex
	shown.modulate = tint
	shown.position = rect.position
	shown.size = rect.size
	shown.visible = true


func fill(rect: Rect2, colour: Color) -> void:
	var node := _fills.take(_f) as ColorRect
	_f += 1
	node.color = colour
	node.position = rect.position
	node.size = rect.size
	node.visible = true


func panel(rect: Rect2, colour: Color, radius: int = 0, border: Color = Color(0, 0, 0, 0),
		bw: int = 0) -> Panel:
	var node := _panels.take(_p) as Panel
	_p += 1
	node.position = rect.position
	node.size = rect.size
	WikiText.style_panel(node, colour, radius, border, bw)
	node.visible = true
	return node


static func _paint_size(size: Variant) -> Variant:
	if size is StringName or size is String:
		return size
	return UiTypography.resolve(size)


func label(baseline: Vector2, text: String, size: Variant, bold: bool, colour: Color) -> void:
	var node := _labels.take(_l) as Label
	_l += 1
	_single_line(node)
	node.text = text
	WikiText.style(node, _paint_size(size), bold, colour)
	WikiText.place(node, baseline)
	node.visible = true


func text_right(right_x: float, baseline_y: float, text: String, size: Variant, bold: bool,
		colour: Color) -> void:
	var node := _labels.take(_l) as Label
	_l += 1
	_single_line(node)
	WikiText.style(node, _paint_size(size), bold, colour)
	WikiText.right(node, text, right_x, baseline_y)
	node.visible = true


func text_center(cx: float, baseline_y: float, text: String, size: Variant, bold: bool,
		colour: Color) -> void:
	var node := _labels.take(_l) as Label
	_l += 1
	_single_line(node)
	WikiText.style(node, _paint_size(size), bold, colour)
	WikiText.center(node, text, cx, baseline_y)
	node.visible = true


func wrapped(rect: Rect2, text: String, size: Variant, bold: bool, colour: Color) -> void:
	var node := _labels.take(_l) as Label
	_l += 1
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	node.clip_text = false
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	WikiText.style(node, _paint_size(size), bold, colour)
	node.position = rect.position
	node.size = rect.size
	node.text = text
	node.visible = true


static func _single_line(node: Label) -> void:
	node.autowrap_mode = TextServer.AUTOWRAP_OFF
	node.clip_text = true
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func line(a: Vector2, b: Vector2, colour: Color, width: float) -> void:
	var span := b - a
	var length := span.length()
	var node := _fills.take(_f) as ColorRect
	_f += 1
	node.color = colour
	node.size = Vector2(maxf(length, 1.0), width)
	node.pivot_offset = node.size * 0.5
	node.position = (a + b) * 0.5 - node.size * 0.5
	node.rotation = span.angle()
	node.visible = true


func button(rect: Rect2, text: String, size: Variant, hover: bool, primary: bool) -> void:
	var base: Color = UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light")
	var node := _panels.take(_p) as Panel
	_p += 1
	node.position = rect.position
	node.size = rect.size
	WikiText.style_panel(node, base.lightened(0.06) if hover else base, 7)
	node.visible = true
	var ink: Color = UiTheme.color(&"ink") if primary else (
		UiTheme.color(&"text") if hover else UiTheme.color(&"dim"))
	text_center(rect.get_center().x,
		rect.position.y + rect.size.y * 0.5 + float(UiTypography.resolve(size)) * 0.36,
		text, size, true, ink)


func strip(origin: Vector2, rects: Array, chips: Array, short: bool, scroll: float,
		view_w: float, followed: Dictionary, mouse: Vector2, cue_left := false,
		cue_right := false) -> void:
	_strip.visible = true
	_strip.position = origin
	_strip.settle(rects, chips, short, scroll, view_w, followed, mouse)
	move_child(_strip, mini(1, get_child_count() - 1))
	_cue_left.visible = cue_left and view_w > 0.0
	_cue_right.visible = cue_right and view_w > 0.0
	if _cue_left.visible:
		_cue_left.position = origin
		_cue_left.size = Vector2(18.0, WikiPageStrip.H)
	if _cue_right.visible:
		_cue_right.position = Vector2(origin.x + view_w - 18.0, origin.y)
		_cue_right.size = Vector2(18.0, WikiPageStrip.H)
