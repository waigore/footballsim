class_name StatusBar
extends Control

var rebuilds := 0

var _background: ColorRect = null
var _rule: ColorRect = null
var _context: Label = null
var _tip: Label = null
var _key := ""
var _zone := {}


func _init() -> void:
	name = "StatusBar"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = UiTheme.theme()
	_build()
	visible = false


func _build() -> void:
	_background = ColorRect.new()
	_background.name = "Background"
	_background.color = UiTheme.color(&"bg")
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"border")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	_context = _label("Context", &"soft")
	add_child(_context)
	_tip = _label("Tip", &"dim")
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_tip)


func _label(node_name: String, ink: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_font_override("font", UiTheme.medium())
	label.add_theme_font_size_override("font_size", StatusBarLayout.font_size())
	label.add_theme_color_override("font_color", UiTheme.color(ink))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	return label


func present(save_open: bool, save_name: String, season_label: String, date: String,
		tip_full: String, tip_short: String, vp: Vector2, margins: Vector4,
		header_shows: bool, column: Rect2 = Rect2()) -> bool:
	var key := _key_for(save_open, save_name, season_label, date, tip_full, tip_short,
		vp, margins, header_shows, column)
	if key == _key:
		return false
	_key = key
	rebuilds += 1
	_apply(save_open, save_name, season_label, date, tip_full, tip_short, vp, margins,
		header_shows, column)
	return true


func _key_for(save_open: bool, save_name: String, season_label: String, date: String,
		tip_full: String, tip_short: String, vp: Vector2, margins: Vector4,
		header_shows: bool, column: Rect2) -> String:
	var font: Font = UiTheme.medium()
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%d|%.2f" % [save_open, save_name, season_label,
		date, tip_full, tip_short, vp, margins, header_shows, column,
		StatusBarLayout.font_size(), StatusBarLayout.text_h(font)]


func _apply(save_open: bool, save_name: String, season_label: String, date: String,
		tip_full: String, tip_short: String, vp: Vector2, margins: Vector4,
		header_shows: bool, column: Rect2) -> void:
	var font: Font = UiTheme.medium()
	var read_size := StatusBarLayout.font_size()
	_context.add_theme_font_size_override("font_size", read_size)
	_tip.add_theme_font_size_override("font_size", read_size)
	var out: Dictionary = StatusBarLayout.layout(font, vp, margins, header_shows, save_open,
		save_name, season_label, date, tip_full, tip_short, column)
	_zone = {}
	if not bool(out["shown"]):
		visible = false
		_context.text = ""
		_tip.text = ""
		return
	var rect: Rect2 = out["rect"]
	var range: Vector2 = out["bounds"]
	visible = true
	position = rect.position
	size = rect.size
	_background.position = Vector2.ZERO
	_background.size = rect.size
	_rule.position = Vector2.ZERO
	_rule.size = Vector2(rect.size.x, 1.0)
	var ctx := str(out["context"])
	var tip := str(out["tip"])
	var span: float = maxf(range.y - range.x, 0.0)
	_context.text = ctx
	_context.visible = ctx != ""
	_context.position = Vector2(range.x, 0.0)
	_context.size = Vector2(span, rect.size.y)
	_tip.text = tip
	_tip.visible = tip != ""
	_tip.position = Vector2(range.x, 0.0)
	_tip.size = Vector2(span, rect.size.y)
	var zr: Rect2 = out["date_rect"]
	if zr.size.x > 0.0:
		_zone = {"rect": zr, "date": str(out["date"])}


func date_zone() -> Dictionary:
	return _zone.duplicate()


func shown() -> bool:
	return visible
