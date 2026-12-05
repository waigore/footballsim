extends SceneTree

## Evidence capture for the chunked create/Continue work (#875): the busy door
## with its live step count while the job is still stepping across frames.
## Writes a PNG per pose into `res://shots/`.
##
##   godot --path . --script res://tools/league_busy_work_shots.gd

const SEED := 8731

var scene = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Busy Work Evidence", "generated", "fixture_days", SEED,
		["PL", "LL", "BL"])
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	league.show_season(season)
	await _frames(3)
	await _shot("league_work_hub_idle")
	league.screen.season.record.fixtures.set_watch(
		str((season.record.fixtures.pending_upto(season.save.current_date())[0])["id"]), false)
	league.screen.click("continue")
	await _frames(2)
	print("BUSY continue busy=%s door=%s done=%d/%d" % [league.screen.busy,
		league.screen.busy_door, league.screen.busy_done, league.screen.busy_total])
	await _shot("league_work_busy_continue", 1)
	LeagueBusy.run_to_end(league.screen)
	await _frames(2)
	league.screen.pages.open_wizard()
	await _frames(2)
	league.screen.click("create")
	await _frames(2)
	print("BUSY create busy=%s door=%s done=%d/%d" % [league.screen.busy,
		league.screen.busy_door, league.screen.busy_done, league.screen.busy_total])
	await _shot("league_work_busy_create", 1)
	LeagueBusy.run_to_end(league.screen)
	await _frames(2)
	league.screen.pages.open_wizard()
	await _frames(2)
	league.screen.click("back")
	await RenderingServer.frame_post_draw
	print("BUSY back busy=%s door=%s mode=%s" % [league.screen.busy,
		league.screen.busy_door, league.screen.mode])
	_save("league_work_busy_back")
	await _frames(3)
	print("BUSY back landed mode=%s busy=%s" % [league.screen.mode, league.screen.busy])
	print("EXIT mode=%s busy=%s" % [league.screen.mode, league.screen.busy])
	quit()

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _shot(name: String, settle: int = 3) -> void:
	await _frames(settle)
	_save(name)

func _save(name: String) -> void:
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
