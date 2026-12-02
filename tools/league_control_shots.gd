extends SceneTree

## Evidence capture for #514: the league table as a Control tree. Shoots the
## four screens the table slice touches at the desktop sheet (1600 x 900): the
## hub, the table, the calendar and the encyclopedia's league page.
##
##   xvfb-run -a godot --path . --script res://tools/league_control_shots.gd

var scene = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	root.size = Vector2i(1600, 900)
	await _frames(4)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Table Evidence", "generated", "fixture_days", 2026)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var guard := 0
	while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
		season.advance()
		guard += 1
	league.show_season(season)
	await _frames(4)
	await _shot("issue514_table_hub_1600")
	league.screen.click("table")
	await _shot("issue514_table_full_1600")
	league.screen.click("tbl:mode:compact")
	await _shot("issue514_table_compact_1600")
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	league.screen.click("calendar")
	await _shot("issue514_table_calendar_1600")
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	league.screen.pages.close()
	await _frames(3)
	scene.menus.close()
	await _frames(2)
	scene.wiki_host.open_page(WikiModel.LEAGUE, "")
	await _frames(4)
	await _shot("issue514_table_encyclopedia_1600")
	print("EXIT season=", season.save.slug)
	quit()


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	await _frames(4)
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
	print("SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])
