class_name HostPort
extends RefCounted


var game = null


func _init(host: Variant = null) -> void:
	game = host


func _has(field: String) -> bool:
	return is_instance_valid(game) and field in game


func alive() -> bool:
	return is_instance_valid(game)


func paused() -> bool:
	return bool(game.paused) if _has("paused") else false


func set_paused(on: bool) -> void:
	if _has("paused"):
		game.paused = on


func touch() -> bool:
	return bool(game.touch) if _has("touch") else false


func chrome_scale() -> float:
	return float(game.chrome_scale) if _has("chrome_scale") else 1.0


func hud_layer():
	return game.hud_layer if _has("hud_layer") else null


func hud_visible() -> bool:
	var layer = hud_layer()
	return layer != null and layer.visible


func set_hud_visible(on: bool) -> void:
	var layer = hud_layer()
	if layer != null:
		layer.visible = on


func select_layer():
	return game.sel_layer if _has("sel_layer") else null


func set_select_visible(on: bool) -> void:
	var layer = select_layer()
	if layer != null:
		layer.visible = on


func select_open() -> bool:
	return bool(game.select_open) if _has("select_open") else false


func clear_select() -> void:
	if _has("select_open"):
		game.select_open = false


func menus():
	return game.menus if _has("menus") else null


func wiki():
	return game.wiki_host if _has("wiki_host") else null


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
