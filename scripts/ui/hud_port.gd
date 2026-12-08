class_name HudPort
extends HostPort


func paused() -> bool:
	return _flag("paused")


func touch() -> bool:
	return _flag("touch")


func chrome_scale() -> float:
	return float(game.chrome_scale) if _has("chrome_scale") else 1.0


func hud_layer() -> Object:
	return _field("hud_layer")


func hud_visible() -> bool:
	return _control_shown(hud_layer())


func set_hud_visible(on: bool) -> void:
	_show(hud_layer(), on)


func select_layer() -> Object:
	return _field("sel_layer")


func set_select_visible(on: bool) -> void:
	_show(select_layer(), on)


func select_open() -> bool:
	return _flag("select_open")


func clear_select() -> void:
	if _has("select_open"):
		game.select_open = false


func set_paused(on: bool) -> void:
	if _has("paused"):
		game.paused = on
