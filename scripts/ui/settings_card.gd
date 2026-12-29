class_name SettingsCard
extends Panel


const HUD_ROW_HINT := SettingsPrefsCard.HUD_ROW_HINT
const EDGE := SettingsPrefsLayout.EDGE

var prefs: SettingsPrefsCard = null

var _box: StyleBox = null


func _init() -> void:
	name = "Card"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_box = UiTheme.box(&"Panel", &"panel")
	if _box != null:
		add_theme_stylebox_override("panel", _box)
	prefs = SettingsPrefsCard.new()
	prefs.name = "Prefs"
	prefs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prefs)
	prefs.build()


func show_values(volume: float, hud_on: bool, match_mode: String, currency: String,
		touch: bool) -> void:
	prefs.show_values(volume, hud_on, match_mode, currency, touch)


func set_grid_mode(on: bool) -> void:
	prefs.set_grid_mode(on)
	if not on and _box != null:
		add_theme_stylebox_override("panel", _box)
	elif on:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func settle(viewport_h: float, wide: float) -> void:
	custom_minimum_size = Vector2(wide, 0.0)
	size = Vector2(wide, prefs.layout.body_height(viewport_h, wide))
	prefs.layout.lay_body(viewport_h, wide)
	prefs.slider.settle()


func settle_grid(viewport_h: float, grid: Dictionary) -> void:
	var wide: float = float(grid["usable_w"])
	var height: float = prefs.layout.grid_height(viewport_h, grid)
	custom_minimum_size = Vector2(wide, 0.0)
	size = Vector2(wide, height)
	prefs.layout.lay_grid(viewport_h, grid)
	prefs.slider.settle()


func set_compact_captions(compact: bool) -> void:
	prefs.set_compact_captions(compact)


func button_at(p: Vector2) -> String:
	return prefs.button_at(p)


func value_at(p: Vector2) -> float:
	return prefs.value_at(p)


func set_hover(id: String) -> void:
	prefs.set_hover(id)


func rect_for(id: String) -> Rect2:
	if id == "card":
		return get_global_rect()
	return prefs.rect_for(id)
