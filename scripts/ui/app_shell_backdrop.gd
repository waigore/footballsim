class_name AppShellBackdrop
extends Control


var _fallback: ColorRect = null
var _still_a: TextureRect = null
var _still_b: TextureRect = null
var _tint: ColorRect = null
var _scrim: TextureRect = null
var _dim: ColorRect = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_fallback = _make_rect(UiChrome.C_BG)
	_still_a = _make_still()
	_still_b = _make_still()
	_tint = _make_rect(Color(0.008, 0.014, 0.018, 0.18))
	_scrim = TextureRect.new()
	_scrim.name = "Scrim"
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_scrim)
	_dim = _make_rect(Color(0, 0, 0, 0.35))


func settle(screen: String, previous: String, stills: Array, motion: float,
		scrim: GradientTexture2D, vp: Vector2) -> void:
	position = Vector2.ZERO
	size = vp
	var under := screen
	if screen == AppShell.SCREEN_CONFIRM:
		under = previous
	var dimmed := screen == AppShell.SCREEN_CONFIRM
	var shows_backdrop := under in [AppShell.SCREEN_MENU, AppShell.SCREEN_SETTINGS,
		AppShell.SCREEN_CLUBS, AppShell.SCREEN_CLUB_EDIT, AppShell.SCREEN_COMPETITIONS,
		AppShell.SCREEN_COMP_EDIT]
	_render_stills(shows_backdrop, stills, motion, vp)
	_tint.visible = shows_backdrop and not stills.is_empty()
	_scrim.visible = shows_backdrop and scrim != null
	_scrim.texture = scrim
	_scrim.position = Vector2.ZERO
	_scrim.size = vp
	_dim.visible = dimmed
	_dim.position = Vector2.ZERO
	_dim.size = vp


func _render_stills(shows: bool, stills: Array, motion: float, vp: Vector2) -> void:
	_fallback.visible = shows and stills.is_empty()
	_fallback.position = Vector2.ZERO
	_fallback.size = vp
	if not shows or stills.is_empty():
		_still_a.visible = false
		_still_b.visible = false
		return
	var cur: int = MenuStills.current(motion)
	_still_a.visible = true
	_still_a.texture = stills[cur % stills.size()]
	_still_a.position = MenuStills.ken_rect(vp, cur, motion).position
	_still_a.size = MenuStills.ken_rect(vp, cur, motion).size
	_still_a.modulate = Color(1, 1, 1, 1)
	var a: float = MenuStills.fade_alpha(motion)
	if a > 0.001:
		var nxt: int = MenuStills.next(motion)
		_still_b.visible = true
		_still_b.texture = stills[nxt % stills.size()]
		_still_b.position = MenuStills.ken_rect(vp, nxt, motion).position
		_still_b.size = MenuStills.ken_rect(vp, nxt, motion).size
		_still_b.modulate = Color(1, 1, 1, a)
	else:
		_still_b.visible = false


func _make_rect(colour: Color) -> ColorRect:
	var node := ColorRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.color = colour
	add_child(node)
	return node


func _make_still() -> TextureRect:
	var node := TextureRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.visible = false
	add_child(node)
	return node
