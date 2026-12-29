class_name SettingsScreen
extends Control

const HUD_ROW_HINT := SettingsCard.HUD_ROW_HINT
const EDGE := 24.0
const ROW_H := 44.0
const COMPACT_H := 620.0

var mouse := Vector2(-1000.0, -1000.0)
var dragging := false
var touch := false
var volume := 0.0
var hud_on := true
var match_mode := Prefs.DEFAULT_MODE
var currency := Prefs.DEFAULT_CURRENCY

var card: SettingsCard = null
var _back: DoorButton = null
var _title: Label = null
var _rule: ColorRect = null
var _card_accent: ColorRect = null
var _hover := ""
var _closed := true


func _init() -> void:
	name = "Settings"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	visible = false


func _build() -> void:
	_back = DoorButton.new()
	_back.text = "‹  BACK"
	_back.add_theme_font_size_override("font_size", 13)
	add_child(_back)

	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"gold")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	_title = Label.new()
	_title.name = "Title"
	_title.theme_type_variation = &"Band"
	_title.text = "SETTINGS"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", 38)
	add_child(_title)

	card = SettingsCard.new()
	add_child(card)

	_card_accent = ColorRect.new()
	_card_accent.name = "CardAccent"
	_card_accent.color = UiTheme.color(&"gold")
	_card_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card_accent)


func open(next_volume: float, next_hud: bool, next_mode: String, next_currency: String,
		is_touch: bool, viewport: Vector2) -> void:
	volume = next_volume
	hud_on = next_hud
	match_mode = Prefs.normalize_mode(next_mode)
	currency = Prefs.normalize_currency(next_currency)
	touch = is_touch
	dragging = false
	_hover = ""
	_closed = false
	visible = true
	show_values()
	settle(viewport)


func close() -> void:
	_closed = true
	dragging = false
	visible = false


func is_open() -> bool:
	return not _closed


func show_values() -> void:
	card.show_values(volume, hud_on, match_mode, currency, touch)


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp := viewport
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	_back.position = Vector2(EDGE, 12.0)
	_back.size = Vector2(116.0, ROW_H)
	var compact := vp.y < COMPACT_H
	card.set_compact_captions(compact)
	_title.add_theme_font_size_override("font_size", 30 if compact else 38)
	var rule_w := 48.0 if compact else 54.0
	_rule.size = Vector2(rule_w, 3.0)
	_rule.position = Vector2(vp.x * 0.5 - rule_w * 0.5, vp.y * (0.135 if compact else 0.185))
	_title.size = Vector2(minf(vp.x - 2.0 * EDGE, 640.0), 36.0 if compact else 44.0)
	_title.position = Vector2(vp.x * 0.5 - _title.size.x * 0.5, vp.y * (0.195 if compact else 0.235) - 30.0)
	var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS)
	var wide: float = float(grid["usable_w"])
	var cols: int = int(grid["cols"])
	card.set_grid_mode(cols > 1)
	_card_accent.visible = cols <= 1
	if cols > 1:
		card.settle_grid(vp.y, grid)
	else:
		card.settle(vp.y, wide)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var top_limit := _title.position.y + _title.size.y + 8.0
	var bottom_limit := floor_y - 12.0 - card.size.y
	var titled := bottom_limit >= top_limit
	_title.visible = titled
	_rule.visible = titled
	var card_y := clampf(vp.y * (0.33 if compact else 0.30), top_limit if titled else 8.0,
		maxf(bottom_limit, top_limit if titled else 8.0))
	card.position = Vector2((vp.x - wide) * 0.5, card_y)
	_card_accent.position = card.position + Vector2(1.0, 12.0)
	_card_accent.size = Vector2(3.0, 34.0)


func button_at(p: Vector2) -> String:
	if _closed:
		return ""
	var id := card.button_at(p)
	if id != "":
		return id
	if _back.get_global_rect().has_point(p):
		return "back"
	return ""


func click(p: Vector2) -> String:
	var id := button_at(p)
	if id == "track":
		dragging = true
	return id


func value_at(p: Vector2) -> float:
	return card.value_at(p)


func set_mouse(p: Vector2) -> void:
	mouse = p
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	card.set_hover(next)


func rect_for(id: String) -> Rect2:
	if id == "back":
		return _back.get_global_rect()
	return card.rect_for(id)
