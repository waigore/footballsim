class_name AppShellNav
extends RefCounted


var shell = null


func _init(host: Control) -> void:
	shell = host


func relayout() -> void:
	var vp: Vector2 = shell.design_vp()
	if shell.menu != null and shell.screen == AppShell.SCREEN_MENU:
		shell.menu.show_menu(shell.has_match, shell.volume, shell.touch, vp,
			shell.has_season, shell.menu_context)
	elif shell.menu != null and shell.menu.visible:
		shell.menu.settle(vp)
	if shell.settings != null and shell.settings.is_open():
		shell.settings.settle(vp)
	if shell.clubs != null and shell.clubs.is_open():
		shell.clubs.settle(vp)
	if shell.comps != null and shell.comps.is_open():
		shell.comps.settle(vp)
	for editor in [shell.wizard, shell.comp_wizard]:
		if editor != null and editor.is_open():
			editor.settle(vp)
	if shell.confirm != null and shell.screen == AppShell.SCREEN_CONFIRM:
		shell.confirm.settle(vp)


func open_menu(has_match_now: bool, has_season_now: bool = false) -> void:
	var surface := "shell:menu"
	QueryMeter.begin(surface)
	_open_menu(has_match_now, has_season_now)
	QueryMeter.end(surface)


func _open_menu(has_match_now: bool, has_season_now: bool) -> void:
	shell.has_match = has_match_now
	shell.has_season = has_season_now
	shell.screen = AppShell.SCREEN_MENU
	shell.prev_screen = AppShell.SCREEN_NONE
	shell.volume = Prefs.load_bgm(shell.prefs_path)
	if shell.settings != null:
		shell.settings.close()
	if shell.clubs != null:
		shell.clubs.close()
	if shell.comps != null:
		shell.comps.close()
	for editor in [shell.wizard, shell.comp_wizard]:
		if editor != null:
			editor.close()
	shell.menu_context = StatusContext.open_context(LeagueSeason.active)
	if shell.menu != null:
		shell.menu.show_menu(has_match_now, shell.volume, shell.touch, shell.design_vp(),
			has_season_now, shell.menu_context)
	if shell.music != null:
		shell.music.set_volume(shell.volume)
		shell.music.play_menu()
	shell.visible = true
	shell.queue_redraw()
	shell.screen_changed.emit()


func open_settings() -> void:
	var surface := "shell:settings"
	QueryMeter.begin(surface)
	_open_settings()
	QueryMeter.end(surface)


func _open_settings() -> void:
	shell.screen = AppShell.SCREEN_SETTINGS
	shell.prev_screen = AppShell.SCREEN_NONE
	if shell.menu != null:
		shell.menu.hide_menu()
	shell.volume = Prefs.load_bgm(shell.prefs_path)
	shell.hud_visible = Prefs.load_hud(shell.prefs_path)
	shell.match_mode = Prefs.load_mode(shell.prefs_path)
	shell.currency = Prefs.load_currency(shell.prefs_path)
	if shell.music != null:
		shell.music.play_menu()
	shell.visible = true
	if shell.settings != null:
		shell.settings.open(
			shell.volume, shell.hud_visible, shell.match_mode, shell.currency, shell.touch,
			shell.design_vp()
		)
	shell.queue_redraw()
	shell.screen_changed.emit()


func show_settings() -> void:
	if shell.settings != null and shell.settings.is_open():
		shell.settings.volume = shell.volume
		shell.settings.hud_on = shell.hud_visible
		shell.settings.match_mode = shell.match_mode
		shell.settings.currency = shell.currency
		shell.settings.show_values()
		shell.settings.settle(shell.design_vp())


func open_quit_confirm() -> void:
	var surface := "shell:confirm"
	QueryMeter.begin(surface)
	_open_quit_confirm()
	QueryMeter.end(surface)


func _open_quit_confirm() -> void:
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return
	shell.prev_screen = shell.screen
	shell.screen = AppShell.SCREEN_CONFIRM
	shell.state.confirm_action = "quit"
	shell.visible = true
	raise_confirm()
	shell.queue_redraw()
	shell.screen_changed.emit()


func open_new_league_confirm() -> void:
	var surface := "shell:confirm"
	QueryMeter.begin(surface)
	_open_new_league_confirm()
	QueryMeter.end(surface)


func _open_new_league_confirm() -> void:
	if shell.screen == AppShell.SCREEN_CONFIRM:
		return
	shell.prev_screen = shell.screen
	shell.screen = AppShell.SCREEN_CONFIRM
	shell.state.confirm_action = "new_league"
	shell.visible = true
	raise_new_league_confirm()
	shell.queue_redraw()
	shell.screen_changed.emit()


func confirm_body() -> String:
	if shell.prev_screen == AppShell.SCREEN_NONE:
		return "The match in progress will end and the game will close."
	return "The game will close."


func raise_confirm() -> void:
	if shell.confirm == null:
		return
	shell.confirm.open(
		"QUIT FOOTBALL SIM?", confirm_body(), "QUIT", "CANCEL", shell.design_vp(), shell.touch
	)
	shell.confirm.move_to_front()


func raise_new_league_confirm() -> void:
	if shell.confirm == null:
		return
	shell.confirm.open(
		"START A NEW SEASON?", "Your current season stays on disk.", "START", "CANCEL",
		shell.design_vp(), shell.touch
	)
	shell.confirm.move_to_front()


func on_confirmed() -> void:
	if shell.screen != AppShell.SCREEN_CONFIRM:
		return
	if shell.state.confirm_action == CustomClubsFlow.CONFIRM_ACTION:
		shell.clubs_flow.on_confirmed()
		return
	if shell.state.confirm_action == CustomCompetitionsFlow.COMPETITION_ACTION:
		shell.comps_flow.on_confirmed()
		return
	if shell.state.confirm_action == "new_league":
		shell.state.confirm_action = "quit"
		shell.new_league_requested.emit()
		if shell.screen == AppShell.SCREEN_CONFIRM:
			cancel_confirm()
		return
	on_confirm_quit()


func on_confirm_quit() -> void:
	if shell.screen != AppShell.SCREEN_CONFIRM:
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
	if shell.clubs != null:
		shell.clubs.close()
	if shell.comps != null:
		shell.comps.close()
	for editor in [shell.wizard, shell.comp_wizard]:
		if editor != null:
			editor.close()
	if shell.confirm != null:
		shell.confirm.close()
	if shell.music != null and not keep_music:
		shell.music.stop()
	shell.screen_changed.emit()


func cancel_confirm() -> void:
	if shell.screen != AppShell.SCREEN_CONFIRM:
		return
	if shell.state.confirm_action == CustomClubsFlow.CONFIRM_ACTION:
		shell.clubs_flow.on_cancelled()
		return
	if shell.state.confirm_action == CustomCompetitionsFlow.COMPETITION_ACTION:
		shell.comps_flow.on_cancelled()
		return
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


func set_currency(code: String) -> void:
	if not MarketCurrency.currencies().has(code):
		return
	var before: String = shell.state.currency
	shell.state.set_currency(code)
	if shell.state.currency == before:
		return
	Prefs.save_currency(shell.state.currency, shell.prefs_path)
	show_settings()
	shell.queue_redraw()
