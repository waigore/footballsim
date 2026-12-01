class_name SectionCaption
extends Control


const SIZE := 10

var text := ""

var _label: Label = null
var _rule: ColorRect = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	_label = Label.new()
	_label.name = "Label"
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.bold())
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SIZE))
	_label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_label)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = Color(UiTheme.color(&"text"), 0.10)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)


func show_caption(rect: Rect2, label: String) -> void:
	position = rect.position
	size = rect.size
	visible = true
	text = label
	_label.text = label
	_label.position = Vector2.ZERO
	_label.size = Vector2(size.x, size.y)
	var width: float = _label.get_theme_font("font").get_string_size(label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, _label.get_theme_font_size("font_size")).x
	var rule_x: float = minf(width + 8.0, size.x)
	_rule.position = Vector2(rule_x, size.y * 0.5)
	_rule.size = Vector2(maxf(size.x - rule_x, 0.0), 1.0)
