class_name MenuPort
extends HostPort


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
