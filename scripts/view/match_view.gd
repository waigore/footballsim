class_name MatchView
extends RefCounted


var game = null

func _init(host) -> void:
	game = host


static func default_camera_mode() -> String:
	return "follow" if DisplayCaps.is_mobile() else "full"


func design(p: Vector2, scale := -1.0) -> Vector2:
	return p / maxf(game.hud_scale if scale < 0.0 else scale, 0.001)

func button_at(p: Vector2) -> String:
	return game.hud.button_at(design(p))


func pick(p: Vector2) -> int:
	var world: Vector2 = game.get_viewport().get_canvas_transform().affine_inverse() * p
	var best = null
	var reach: float = 2.8 if game.touch else 1.7
	var bd := reach * reach
	for q in game.engine.players:
		if q.sent_off:
			continue
		var d: float = q.pos.distance_squared_to(world)
		if d < bd:
			bd = d
			best = q
	return -1 if best == null else best.id


func hover(screen: Vector2) -> void:
	game.hover_id = pick(screen)
	game.actors.hover_id = game.hover_id
	game.hud.mouse = design(screen)
	if not game.touch:
		var over_button: bool = game.hud.button_at(game.hud.mouse) != ""
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if (game.hover_id >= 0 or over_button) else Input.CURSOR_ARROW)


func ticks_this_frame(delta: float) -> int:
	var fast: bool = game.mode != "full" and game.fast_mode
	game.accumulator += delta * 60.0 * (24.0 if fast else game.speed)
	var n: int = int(game.accumulator)
	game.accumulator -= n
	return mini(n, 60 if fast else 120)


func set_mode(next: String) -> void:
	game.mode = Prefs.normalize_mode(next)
	if game.mode == "full":
		game.fast_mode = false
		game.in_highlight = false
		game.highlight_until = -1.0
		game.paused = false
		game.speed = 1.0
		return
	game.fast_mode = not game.in_highlight
	if not game.in_highlight:
		game.highlight_until = -1.0
