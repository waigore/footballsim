class_name NationLabel
extends Control

const FLAG_GAP := 8.0
const COMPACT_WIDTH := 560.0

var _flag: TextureRect
var _text: Label


func _init() -> void:
	name = "NationLabel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	visible = false
	_flag = TextureRect.new()
	_flag.name = "Flag"
	_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flag.visible = false
	add_child(_flag)
	_text = Label.new()
	_text.name = "Text"
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.clip_text = true
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.add_theme_font_override(&"font", UiTheme.bold())
	_text.add_theme_color_override(&"font_color", UiTheme.color(&"text"))
	add_child(_text)


func settle(rect: Rect2, country: String, compact_mode: bool, px: Variant) -> void:
	position = rect.position
	size = rect.size
	visible = true
	var flag := flag_for(country)
	var lead := 0.0
	_flag.visible = flag != null
	if flag != null:
		var box := EntityLabel.flag_box(EntityLabel.icon_size(rect.size.y).y)
		lead = box.x + FLAG_GAP
		_flag.texture = flag
		_flag.position = Vector2(0.0, (rect.size.y - box.y) * 0.5)
		_flag.size = box
	var room := maxf(rect.size.x - lead, 0.0)
	if px is StringName or px is String:
		UiTypography.apply(_text, StringName(px))
		_text.add_theme_font_override(&"font", UiTheme.bold())
	else:
		_text.add_theme_font_size_override(&"font_size", UiTypography.resolve(int(px)))
	_text.position = Vector2(lead, 0.0)
	_text.size = Vector2(room, rect.size.y)
	_text.text = LeagueColumns.fit_name(text_for(country, compact_mode),
		UiTheme.bold(), px, room)


static func compact(usable_width: float) -> bool:
	return usable_width < COMPACT_WIDTH


static func code_for(country: String) -> String:
	return MarketNationalities.code_of(country).to_upper()


static func text_for(country: String, compact_mode: bool) -> String:
	if compact_mode:
		var code := code_for(country)
		if code != "":
			return code
	return country.to_upper()


static func flag_for(country: String) -> Texture2D:
	return EntityLabel.country_flag(country)


static func need(country: String, compact_mode: bool, row_h: float, px: int) -> float:
	var lead := 0.0
	if flag_for(country) != null:
		lead = EntityLabel.icon_size(row_h).x + FLAG_GAP
	return lead + UiChrome.text_width(UiTheme.bold(), text_for(country, compact_mode), px)
