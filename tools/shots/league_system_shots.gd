extends "res://tools/shots/harness.gd"

## Evidence capture for the System sheet (#109).
##
## Boots the real game scene, builds a generated season and plays three rounds so
## the date and table have a shape, then shoots:
##
##   * the hub with its `SYSTEM` door,
##   * the System sheet itself,
##   * Save As with its name field open,
##   * the load list opened from inside the season.
##
## Writes a PNG per pose into `res://shots/` and prints what it shot.
## Run it on a display; a headless run has no frame to read back.
##
##   godot --path . --script res://tools/shots/league_system_shots.gd

func _initialize() -> void:
	boot()
	root.size = Vector2i(1600, 900)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("System Evidence", "generated", "fixture_days", 2026)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var guard := 0
	while season.record.fixtures.completed_matchdays() < 3 and guard < 10:
		season.advance()
		guard += 1
	league.show_season(season)
	await _shot("issue109_hub_system_door", 4)
	league.screen.click("system")
	await _shot("issue109_system", 4)
	_print_doors(league, "system")
	league.screen.click("sys:save")
	await _shot("issue109_save_as", 4)
	print("SAVE AS name=", league.screen.state.sys["name"])
	league.screen.click("sys:cancel")
	await _frames(2)
	_scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
	await _frames(3)
	await _shot("issue109_system_phone", 4)
	league.screen.click("sys:save")
	await _shot("issue109_save_as_phone", 4)
	league.screen.click("sys:cancel")
	_scale(0.0)
	await _frames(3)
	league.screen.click("sys:quick")
	await _shot("issue109_quick_saved", 4)
	print("QUICK status=", league.screen.state.sys["status"])
	league.screen.click("sys:load")
	await _shot("issue109_load_from_season", 4)
	print("LOAD mode=", league.screen.mode, " saves=", league.screen.state.saves.size())
	print("EXIT season=", season.save.slug)
	quit()

func _print_doors(league: LeagueHost, label: String) -> void:
	var ids: Array = []
	for item in league.screen.buttons:
		if str(item["id"]) != "":
			ids.append(str(item["id"]))
	print(label, " doors=", ", ".join(PackedStringArray(ids)))

func _scale(ui_scale: float) -> void:
	scene.dev.ui_scale = ui_scale
	scene._sync_overlay_scale()
	if scene.menus.league.screen.is_open():
		scene.menus.league.screen.refresh()
