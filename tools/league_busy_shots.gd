extends SceneTree

## Evidence capture for the busy button flip on CREATE SEASON and CONTINUE
## (issues #873/#874/#875). Boots the real game scene, builds a generated
## season with several leagues, presses CONTINUE and grabs the hub while the
## job is still running, then opens NEW LEAGUE and grabs CREATE SEASON mid-build.
## Writes a PNG per pose into `res://shots/`.
##
##   godot --path . --script res://tools/league_busy_shots.gd

const SEED := 8730

const SETTLE := 6

var scene = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Busy Evidence", "generated", "fixture_days", SEED,
		["PL", "LL", "BL"])
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	league.show_season(season)
	await _frames(3)
	await _shot("league_hub_idle_desktop")
	league.screen.click("continue")
	await _frames(1)
	print("BUSY continue mode=%s busy=%s done=%d/%d" % [league.screen.mode, league.screen.busy,
		league.screen.busy_done, league.screen.busy_total])
	await _shot("league_busy_continue_desktop", 1)
	league.screen.finish_work()
	await _frames(3)
	league.screen.pages.open_wizard()
	await _frames(3)
	league.screen.click("create")
	await _frames(1)
	print("BUSY create mode=%s busy=%s done=%d/%d" % [league.screen.mode, league.screen.busy,
		league.screen.busy_done, league.screen.busy_total])
	await _shot("league_busy_create_desktop", 1)
	league.screen.finish_work()
	await _frames(3)
	print("EXIT create mode=%s busy=%s" % [league.screen.mode, league.screen.busy])
	quit()

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _shot(name: String, settle: int = SETTLE) -> void:
	await _frames(settle)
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
