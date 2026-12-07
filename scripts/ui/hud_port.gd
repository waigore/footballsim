class_name HudPort
extends RefCounted


var game: Object = null

var _probe := HostProbe.new()


func _init(host: Object = null) -> void:
	_probe.host = host
	game = host


func alive() -> bool:
	return _probe.alive()


func paused() -> bool:
	return _probe.flag("paused")


func touch() -> bool:
	return _probe.flag("touch")


func chrome_scale() -> float:
	return float(game.chrome_scale) if _probe.has("chrome_scale") else 1.0


func hud_layer() -> Object:
	return _probe.field("hud_layer")


func hud_visible() -> bool:
	return _probe.shown(hud_layer())


func set_hud_visible(on: bool) -> void:
	_probe.set_shown(hud_layer(), on)


func select_layer() -> Object:
	return _probe.field("sel_layer")


func set_select_visible(on: bool) -> void:
	_probe.set_shown(select_layer(), on)


func select_open() -> bool:
	return _probe.flag("select_open")


func clear_select() -> void:
	_probe.write("select_open", false)


func set_paused(on: bool) -> void:
	_probe.write("paused", on)


func menus() -> Object:
	return _probe.field("menus")


func wiki() -> Object:
	return _probe.field("wiki_host")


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
