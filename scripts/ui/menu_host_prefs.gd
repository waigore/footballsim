class_name MenuHostPrefs
extends RefCounted


var host: MenuHost = null


func _init(owner: MenuHost) -> void:
	host = owner


func restore_hud() -> void:
	var game = host.game
	var shell = host.shell
	if shell != null and "hud" in game and game.hud != null:
		game.hud.set_hud_visible(Prefs.load_hud(shell.prefs_path), true)


func restore_mode() -> void:
	var game = host.game
	var shell = host.shell
	if "view" in game and game.view != null and shell != null:
		game.view.set_mode(Prefs.load_mode(shell.prefs_path))


func save_mode(mode: String) -> void:
	var shell = host.shell
	if shell == null:
		return
	shell.match_mode = Prefs.normalize_mode(mode)
	Prefs.save_mode(shell.match_mode, shell.prefs_path)


func on_hud_choice(on: bool) -> void:
	var game = host.game
	if "hud" in game and game.hud != null:
		game.hud.set_hud_visible(on, true)


func on_match_mode(mode: String) -> void:
	var game = host.game
	if "view" in game and game.view != null:
		game.view.set_mode(mode)


func persist_hud(on: bool) -> void:
	var shell = host.shell
	Prefs.save_hud(on, shell.prefs_path if shell != null else Prefs.PATH)


func wire() -> void:
	var game = host.game
	var shell = host.shell
	if shell == null:
		return
	shell.hud_visibility_changed.connect(on_hud_choice)
	shell.match_mode_changed.connect(on_match_mode)
	if "hud" in game and game.hud != null:
		game.hud.on_hud_changed = persist_hud
	restore_hud()
	restore_mode()
