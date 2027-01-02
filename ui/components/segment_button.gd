class_name SegmentButton
extends Button

const ROLE := &"meta"
const GAP := 8.0
const HEIGHT := 44.0
const RADIUS := 8

var chosen := false
var hover := false
var key_hint := ""


func _init() -> void:
	custom_minimum_size = Vector2(0.0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func setup(label: String, is_chosen: bool, hint: String = "") -> void:
	text = label
	chosen = is_chosen
	key_hint = hint
	_paint()


func set_hover(value: bool) -> void:
	if hover == value:
		return
	hover = value
	_paint()


func _paint() -> void:
	var gold := UiTheme.color(&"gold")
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(RADIUS)
	box.bg_color = Color(0.16, 0.13, 0.05, 0.96) if chosen else Color(0.05, 0.075, 0.09, 0.96)
	var edge: float = 0.45 if chosen else (0.16 if hover else 0.07)
	box.border_color = Color(gold.r, gold.g, gold.b, edge)
	box.set_border_width_all(1)
	box.content_margin_left = ChromeRhythm.INSET_X
	box.content_margin_right = ChromeRhythm.INSET_X
	box.content_margin_top = ChromeRhythm.INSET_Y
	box.content_margin_bottom = ChromeRhythm.INSET_Y
	add_theme_stylebox_override("normal", box)
	add_theme_stylebox_override("hover", box)
	add_theme_stylebox_override("pressed", box)
	add_theme_stylebox_override("focus", box)
	var ink: Color = gold if chosen else (UiTheme.color(&"text") if hover else UiTheme.color(&"soft"))
	add_theme_color_override("font_color", ink)
	add_theme_color_override("font_hover_color", ink)
	add_theme_color_override("font_pressed_color", ink)
	UiTypography.apply(self, ROLE)
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var min_h: float = ChromeRhythm.pitch(HEIGHT, UiTypography.font(ROLE), ROLE,
		ChromeRhythm.INSET_Y * 2.0)
	custom_minimum_size = Vector2(0.0, min_h)
