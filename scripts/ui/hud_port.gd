class_name HudPort
extends RefCounted


var game: Object = null


func _init(host: Object = null) -> void:
	game = host


func alive() -> bool:
	return is_instance_valid(game)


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


func menus() -> Object:
	return _field("menus")


func wiki() -> Object:
	return _field("wiki_host")


func close_menus(keep_music: bool = false) -> void:
	var host = menus()
	if host != null:
		host.close(keep_music)


func open_menu() -> void:
	var host = menus()
	if host != null:
		host.open_menu()


func ask_quit() -> void:
	var host = menus()
	if host != null:
		host.ask_quit()


func shell_active() -> bool:
	var host = menus()
	if host == null or not ("shell" in host):
		return false
	return host.shell != null and host.shell.active()


func _has(field: String) -> bool:
	return is_instance_valid(game) and field in game


func _field(field: String) -> Variant:
	return game.get(field) if _has(field) else null


func _flag(field: String) -> bool:
	return bool(game.get(field)) if _has(field) else false


func _control_shown(target: Variant) -> bool:
	return target != null and bool(target.get("visible"))


func _show(target: Variant, on: bool) -> void:
	if target != null:
		target.set("visible", on)
