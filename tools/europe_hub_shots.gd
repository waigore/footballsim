extends SceneTree

## Evidence capture for the Europe hub as a Control tree (#514).
##
## Boots the real game scene, builds a generated season with the UEFA
## competitions on, plays the qualifying rounds so the hub carries cards, a
## pending draw and a UEFA night, opens the hub and shoots the desktop and
## handset readings.
##
##   xvfb-run -a godot --path . --script res://tools/europe_hub_shots.gd -- \
##     --design=1600x900 --scale=1 --touch=0
##   xvfb-run -a godot --path . --script res://tools/europe_hub_shots.gd -- \
##     --design=913x411 --scale=2 --touch=1

const SEED := 5142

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
	scene.menus.close()
	var season := LeagueSeason.create("Europe Evidence", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var league: LeagueHost = scene.menus.league
	league.show_season(season)
	var screen: LeagueScreen = league.screen
	screen.touch = touch
	screen.ui_scale = float(scale)
	LeagueEuropeActions.open(screen)
	screen.refresh()
	await _frames(3)
	print("MODE ", screen.mode)
	_report(screen)
	await _shot("issue514_europe_hub_%s" % _tag())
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
	var body = screen.sheet_europe.europe_layer()
	print("BODY cards=", body._cards.size(), " captions=", body._captions.size(),
		" chips=", body._chips.size(), " notes=", body._notes.size(),
		" rows=", body.strip._rows.size())
	print("NAMES zones=", screen.rows_names.zones.size() if screen.rows_names != null else -1)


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
