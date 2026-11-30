extends SceneTree

## Evidence capture for the stats screen as a Control tree (#514).
##
## Boots the real game scene, builds a generated season and plays six matchdays
## so the board carries filters, day rows and leaders, opens the stats screen and
## shoots the desktop and handset readings.
##
##   xvfb-run -a godot --path . --script res://tools/stats_board_shots.gd -- \
##     --design=1600x900 --scale=1 --touch=0
##   xvfb-run -a godot --path . --script res://tools/stats_board_shots.gd -- \
##     --design=913x411 --scale=2 --touch=1

const SEED := 5141

var scene = null
var design: Vector2i = Vector2i(1600, 900)
var scale: int = 1
var touch := false

func _initialize() -> void:
	_parse_args()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = design * scale
	DisplayServer.window_set_size(design * scale)
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Stats Evidence", "generated", "fixture_days", SEED)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var guard := 0
	while season.record.fixtures.completed_matchdays() < 6 and guard < 20:
		season.advance()
		guard += 1
	league.show_season(season)
	league.screen.touch = touch
	league.screen.ui_scale = float(scale)
	await _frames(3)
	await _shot("issue514_stats_hub_%s" % _tag())
	league.screen.click("nav:stats")
	league.screen.refresh()
	await _frames(3)
	print("MODE ", league.screen.mode)
	_report(league.screen)
	await _shot("issue514_stats_%s" % _tag())
	var chips: Array = []
	for item in league.screen.buttons:
		if str(item.get("kind", "")) == "chip":
			chips.append(str(item["id"]))
	if not chips.is_empty():
		league.screen.click(str(chips[0]))
		league.screen.refresh()
		await _frames(3)
		await _shot("issue514_stats_filtered_%s" % _tag())
	print("EXIT ok")
	quit()

func _tag() -> String:
	return "phone" if touch else "desktop"

func _report(screen) -> void:
	var ids: Array = []
	for item in screen.buttons:
		if str(item.get("id", "")) != "":
			ids.append(str(item["id"]))
	print("DOORS ", ", ".join(PackedStringArray(ids)))
	var strip = screen.sheet_stats.strip
	print("STRIP nodes=", strip.get_child_count(), " size=", strip.size)

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--design="):
			var parts: PackedStringArray = arg.trim_prefix("--design=").split("x")
			if parts.size() == 2:
				design = Vector2i(int(parts[0]), int(parts[1]))
		elif arg.begins_with("--scale="):
			scale = int(arg.trim_prefix("--scale="))
		elif arg.begins_with("--touch="):
			touch = arg.trim_prefix("--touch=") == "1"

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
	print("SHOT ", name, " ", img.get_size())
