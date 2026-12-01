class_name AppShellNav
extends RefCounted


var shell = null


func _init(host: Control) -> void:
	shell = host


func relayout() -> void:
	var vp: Vector2 = shell.design_vp()
	if shell.menu != null and shell.screen == AppShell.SCREEN_MENU:
		shell.menu.show_menu(shell.has_match, shell.volume, shell.touch, vp, shell.has_season)
	if shell.settings != null and shell.settings.is_open():
		shell.settings.settle(vp)
	if shell.confirm != null and shell.screen == AppShell.SCREEN_CONFIRM:
		shell.confirm.settle(vp)


func open_menu(has_match_now: bool, has_season_now: bool = false) -> void:
	shell.has_match = has_match_now
	shell.has_season = has_season_now
	shell.screen = AppShell.SCREEN_MENU
	shell.prev_screen = AppShell.SCREEN_NONE
	shell.volume = Prefs.load_bgm(shell.prefs_path)
	if shell.settings != null:
		shell.settings.close()
	if shell.menu != null:
		shell.menu.show_menu(has_match_now, shell.volume, shell.touch, shell.design_vp(),
			has_season_now)
	if shell.music != null:
		shell.music.set_volume(shell.volume)
		shell.music.play_menu()
	shell.visible = true
	shell.queue_redraw()
	shell.screen_changed.emit()


func open_settings() -> void:
	shell.screen = AppShell.SCREEN_SETTINGS
	shell.prev_screen = AppShell.SCREEN_NONE
	if shell.menu != null:
		shell.menu.hide_menu()
	shell.volume = Prefs.load_bgm(shell.prefs_path)
	shell.hud_visible = Prefs.load_hud(shell.prefs_path)
	shell.match_mode = Prefs.load_mode(shell.prefs_path)
	if shell.music != null:
		shell.music.play_menu()
	shell.visible = true
	if shell.settings != null:
		shell.settings.open(
			shell.volume, shell.hud_visible, shell.match_mode, shell.touch, shell.design_vp()
		)
	shell.queue_redraw()
	shell.screen_changed.emit()


func show_settings() -> void:
	if shell.settings != null and shell.settings.is_open():
		shell.settings.volume = shell.volume
		shell.settings.hud_on = shell.hud_visible
		shell.settings.match_mode = shell.match_mode
		shell.settings.show_values()
		shell.settings.settle(shell.design_vp())


func open_quit_confirm() -> void:
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return
	shell.prev_screen = shell.screen
	shell.confirm_kind = AppShell.CONFIRM_QUIT
	shell.screen = AppShell.SCREEN_CONFIRM
	shell.visible = true
	raise_confirm()
	shell.queue_redraw()
	shell.screen_changed.emit()


func open_new_league_confirm() -> void:
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return
	shell.prev_screen = shell.screen
	shell.confirm_kind = AppShell.CONFIRM_NEW_LEAGUE
	shell.screen = AppShell.SCREEN_CONFIRM
	shell.visible = true
	raise_confirm()
	shell.queue_redraw()
	shell.screen_changed.emit()


func confirm_body() -> String:
	if shell.confirm_kind == AppShell.CONFIRM_NEW_LEAGUE:
		return "The season you are playing stays on disk. A new season starts fresh."
	if shell.prev_screen == AppShell.SCREEN_NONE:
		return "The match in progress will end and the game will close."
	return "The game will close."


func raise_confirm() -> void:
	if shell.confirm == null:
		return
	if shell.confirm_kind == AppShell.CONFIRM_NEW_LEAGUE:
		shell.confirm.open(
			"START A NEW SEASON?", confirm_body(), "NEW SEASON", "CANCEL",
			shell.design_vp(), shell.touch)
	else:
		shell.confirm.open(
			"QUIT FOOTBALL SIM?", confirm_body(), "QUIT", "CANCEL", shell.design_vp(), shell.touch)
	shell.confirm.move_to_front()


func on_confirm() -> void:
	if shell.screen != AppShell.SCREEN_CONFIRM:
		return
	var kind: String = shell.confirm_kind
	shell.confirm_kind = ""
	if kind == AppShell.CONFIRM_NEW_LEAGUE:
		close(true)
		shell.new_league_requested.emit()
		return
	shell.get_tree().quit()


func back_to_menu() -> void:
	open_menu(shell.has_match, shell.has_season)


func close(keep_music: bool = false) -> void:
	shell.screen = AppShell.SCREEN_NONE
	shell.prev_screen = AppShell.SCREEN_NONE
	shell.visible = false
	if shell.menu != null:
		shell.menu.hide_menu()
	if shell.settings != null:
		shell.settings.close()
	if shell.confirm != null:
		shell.confirm.close()
	if shell.music != null and not keep_music:
		shell.music.stop()
	shell.screen_changed.emit()


func cancel_confirm() -> void:
	if shell.screen != AppShell.SCREEN_CONFIRM:
		return
	shell.confirm_kind = ""
	shell.prev_screen = (
		AppShell.SCREEN_NONE if shell.prev_screen == AppShell.SCREEN_CONFIRM else shell.prev_screen
	)
	if shell.confirm != null:
		shell.confirm.close()
	if shell.prev_screen == AppShell.SCREEN_SETTINGS:
		shell.screen = AppShell.SCREEN_SETTINGS
		shell.prev_screen = AppShell.SCREEN_NONE
		shell.visible = true
		show_settings()
	elif shell.prev_screen == AppShell.SCREEN_MENU:
		open_menu(shell.has_match, shell.has_season)
	else:
		shell.screen = AppShell.SCREEN_NONE
		shell.prev_screen = AppShell.SCREEN_NONE
		shell.visible = false
	shell.queue_redraw()
	shell.screen_changed.emit()


func set_volume(v: float) -> void:
	shell.state.set_volume(v)
	Prefs.save_bgm(shell.state.volume, shell.prefs_path)
	if shell.music != null:
		shell.music.set_volume(shell.state.volume)
	show_settings()
	shell.queue_redraw()


func set_match_mode(mode: String) -> void:
	var before: String = shell.state.match_mode
	shell.state.set_mode(mode)
	if shell.state.match_mode == before:
		return
	Prefs.save_mode(shell.state.match_mode, shell.prefs_path)
	shell.match_mode_changed.emit(shell.state.match_mode)
	show_settings()
	shell.queue_redraw()
