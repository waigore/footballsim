class_name CupCard
extends Panel

const NAME_SIZE := 15
const STAGE_SIZE := 9
const FULL_SIZE := 9
const LINE_SIZE := 11
const HINT_SIZE := 9
const STRIPE_W := 3.0
const PILL_H := 18.0
const PILL_PAD := 18.0
const EDGE := 12.0
const INSET := 14.0

var _stripe: ColorRect = null
var _name: Label = null
var _full: Label = null
var _pill: Panel = null
var _stage: Label = null
var _line: Label = null
var _hint: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(7)
		box.border_width_left = 1
		box.border_width_top = 1
		box.border_width_right = 1
		box.border_width_bottom = 1
		box.border_color = UiTheme.color(&"border")
		add_theme_stylebox_override("panel", box)
	var pill_box := UiTheme.box(&"Panel", &"panel_light")
	if pill_box != null:
		pill_box.set_corner_radius_all(4)
		pill_box.border_width_left = 1
		pill_box.border_width_top = 1
		pill_box.border_width_right = 1
		pill_box.border_width_bottom = 1
		pill_box.border_color = UiTheme.color(&"border")
		pill_box.content_margin_left = 0.0
		pill_box.content_margin_right = 0.0
		pill_box.content_margin_top = 0.0
		pill_box.content_margin_bottom = 0.0
	_build(pill_box)


func _build(pill_box: StyleBoxFlat) -> void:
	_stripe = ColorRect.new()
	_stripe.name = "Stripe"
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stripe)
	_name = _label("Name", NAME_SIZE, true)
	_name.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_name)
	_full = _label("Full", FULL_SIZE, false)
	_full.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_full)
	_pill = Panel.new()
	_pill.name = "Stage"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pill_box != null:
		_pill.add_theme_stylebox_override("panel", pill_box)
	add_child(_pill)
	_stage = _label("StageText", STAGE_SIZE, true)
	_stage.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pill.add_child(_stage)
	_line = _label("Line", LINE_SIZE, true)
	add_child(_line)
	_hint = _label("Hint", HINT_SIZE, false)
	_hint.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_hint)


func show_cup(cup: Dictionary) -> void:
	var pending := bool(cup.get("pending_draw", false))
	var complete := bool(cup.get("complete", false))
	_stripe.color = UiTheme.color(&"gold") if pending else UiTheme.color(&"panel_light")
	_name.text = str(cup.get("name", ""))
	_full.text = str(cup.get("full", ""))
	var lines := LeagueCupsSheet.card_lines(cup)
	_stage.text = str(lines[0])
	_line.text = str(lines[1])
	_line.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if complete else UiTheme.color(&"soft"))
	_hint.text = "THE DRAW IS READY" if pending else "TAP TO READ THE BRACKET"
	settle()


func settle() -> void:
	var w := size.x
	var h := size.y
	_stripe.position = Vector2(0.0, 8.0)
	_stripe.size = Vector2(STRIPE_W, maxf(h - 16.0, 0.0))
	var stage_w: float = UiTheme.bold().get_string_size(_stage.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, STAGE_SIZE).x + PILL_PAD
	_pill.position = Vector2(maxf(w - EDGE - stage_w, INSET), 12.0)
	_pill.size = Vector2(stage_w, PILL_H)
	_stage.position = Vector2.ZERO
	_stage.size = Vector2(stage_w, PILL_H)
	_place(_name, Vector2(INSET, 26.0), NAME_SIZE, maxf(w - EDGE - INSET, 40.0))
	_place_right(_full, Vector2(maxf(_pill.position.x - 8.0, INSET + 40.0), 25.0), FULL_SIZE)
	_place(_line, Vector2(INSET, 48.0), LINE_SIZE, maxf(w - EDGE - INSET, 40.0))
	_place(_hint, Vector2(INSET, h - 12.0), HINT_SIZE, maxf(w - EDGE - INSET, 40.0))


func _place(label: Label, baseline: Vector2, px: int, width: float) -> void:
	var font: Font = label.get_theme_font("font")
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	label.position = Vector2(baseline.x, baseline.y - ascent)
	label.size = Vector2(maxf(width, 0.0), float(px) * 1.4)


func _place_right(label: Label, end: Vector2, px: int) -> void:
	var font: Font = label.get_theme_font("font")
	var text_w := 0.0
	if font != null:
		text_w = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	label.position = Vector2(maxf(end.x - float(text_w), 0.0), end.y - ascent)
	label.size = Vector2(float(text_w) + 2.0, float(px) * 1.4)


func _label(node_name: String, px: int, bold: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	label.add_theme_font_size_override("font_size", px)
	return label
