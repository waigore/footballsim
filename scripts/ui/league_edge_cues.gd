class_name LeagueEdgeCues
extends Control

const W := 46.0
const GLYPH := 18.0
const BANDS := 4


var _left_fade: Array = []
var _right_fade: Array = []
var _left_glyph: Label = null
var _right_glyph: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	visible = false
	for i in range(BANDS):
		var left := ColorRect.new()
		left.name = "LeftFade%d" % i
		left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(left)
		_left_fade.append(left)
		var right := ColorRect.new()
		right.name = "RightFade%d" % i
		right.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(right)
		_right_fade.append(right)
	_left_glyph = _glyph("LeftGlyph", "‹")
	_right_glyph = _glyph("RightGlyph", "›")


func _glyph(node_name: String, glyph: String) -> Label:
	var label := WikiText.label(self, node_name, ChromeDensity.read_size(14), true,
		UiTheme.color(&"gold"))
	label.text = glyph
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.visible = false
	return label


func settle(scroll: float, max_scroll: float, extent: Vector2) -> void:
	var left := scroll > 0.5
	var right := scroll < max_scroll - 0.5
	visible = (left or right) and extent.x > 0.0 and extent.y > 0.0
	if not visible:
		return
	move_to_front()
	position = Vector2.ZERO
	size = extent
	var bg := UiTheme.color(&"bg")
	var band_w: float = W / float(BANDS)
	for i in range(BANDS):
		var fade_alpha: float = 0.9 * (1.0 - float(i) / float(BANDS))
		var colour := Color(bg.r, bg.g, bg.b, fade_alpha)
		var l := _left_fade[i] as ColorRect
		l.visible = left
		l.color = colour
		l.position = Vector2(float(i) * band_w, 0.0)
		l.size = Vector2(band_w + 1.0, extent.y)
		var r := _right_fade[i] as ColorRect
		r.visible = right
		r.color = colour
		r.position = Vector2(extent.x - float(i + 1) * band_w, 0.0)
		r.size = Vector2(band_w + 1.0, extent.y)
	_left_glyph.visible = left
	_left_glyph.position = Vector2(6.0, maxf((extent.y - GLYPH) * 0.5, 0.0))
	_left_glyph.size = Vector2(GLYPH, GLYPH)
	_right_glyph.visible = right
	_right_glyph.position = Vector2(extent.x - GLYPH - 6.0, maxf((extent.y - GLYPH) * 0.5, 0.0))
	_right_glyph.size = Vector2(GLYPH, GLYPH)
