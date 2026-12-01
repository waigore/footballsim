class_name MenuHostActions
extends RefCounted


var host: MenuHost = null


func _init(owner: MenuHost) -> void:
	host = owner


func wire() -> void:
	var shell = host.shell
	if shell == null:
		return
	shell.start_requested.connect(on_start)
	shell.resume_requested.connect(on_resume)
	shell.season_resume_requested.connect(on_season_resume)
	shell.new_league_requested.connect(on_new_league)
	shell.load_league_requested.connect(on_load_league)
	shell.screen_changed.connect(host.input.restack)


func on_start() -> void:
	if host.league != null:
		host.league.detach_season()
	host.match_port.open_select(true)


func on_new_league() -> void:
	if host.league != null:
		host.league.open_wizard()


func on_load_league() -> void:
	if host.league != null:
		host.league.open_load()


func on_resume() -> void:
	host.port.set_hud_visible(true)
	host.port.set_paused(false)


func on_season_resume() -> void:
	if host.league == null or host.league.season == null:
		return
	host.league.show_season(host.league.season)
