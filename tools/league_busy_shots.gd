extends SceneTree


var scene = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Busy Evidence", "generated", "fixture_days", 2026)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var guard := 0
	while season.record.fixtures.completed_matchdays() < 3 and guard < 20:
		season.advance()
		guard += 1
	league.show_season(season)
	await _shot("league_hub_ready")
	var screen: LeagueScreen = league.screen
	screen.set_process(false)
	LeagueBusy.next(screen, LeagueBusy.CONTINUE, func() -> void: pass)
	var mode_before := screen.mode
	var date_before := str(season.state()["date"])
	screen.click("table")
	screen.click("continue")
	print("BUSY busy=", screen.busy, " door=", screen.busy_door,
		" held_mode=", screen.mode == mode_before,
		" held_date=", str(season.state()["date"]) == date_before)
	await _shot("league_hub_busy_continue")
	screen.set_process(true)
	LeagueBusy.release(screen)
	print("BUSY released=", not screen.busy)
	await _shot("league_hub_after_continue")
	screen.pages.open_wizard()
	screen.set_process(false)
	LeagueBusy.next(screen, LeagueBusy.CREATE, func() -> void: pass)
	await _shot("league_wizard_busy_create")
	screen.set_process(true)
	LeagueBusy.release(screen)
	print("EXIT season=", season.save.slug)
	quit()

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _shot(name: String) -> void:
	await _frames(3)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT ", name)
