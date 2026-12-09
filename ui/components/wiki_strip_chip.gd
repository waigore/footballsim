class_name WikiStripChip
extends Control


var label := ""
var accent := UiTheme.color(&"chip_accent")
var gold := false
var hovered := false

var _bg: ColorRect = null
var _stripe: ColorRect = null
var _text: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	_bg = ColorRect.new()
	_bg.name = "Bg"
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_stripe = ColorRect.new()
	_stripe.name = "Stripe"
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stripe)
	_text = Label.new()
	_text.name = "Label"
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.clip_text = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("font", UiTheme.bold())
	_text.add_theme_font_size_override("font_size", WikiPageStrip.SIZE)
	add_child(_text)


func show_chip(rect: Rect2, text: String, accent_colour: Color, is_gold: bool,
		is_hovered: bool) -> void:
	position = rect.position
	size = rect.size
	visible = true
	label = text
	accent = accent_colour
	gold = is_gold
	hovered = is_hovered
	_paint()


func _paint() -> void:
	_bg.position = Vector2.ZERO
	_bg.size = size
	_bg.color = Color(0.075, 0.105, 0.125, 1.0 if hovered else 0.95)
	_stripe.position = Vector2.ZERO
	_stripe.size = Vector2(4.0, size.y)
	_stripe.color = accent
	_text.text = label
	_text.position = Vector2(14.0, 0.0)
	_text.size = Vector2(maxf(size.x - 14.0, 0.0), size.y)
	_text.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if gold else UiTheme.color(&"text"))
