extends SceneTree

## Evidence capture for ADVANCE TO DATE live progress and stop (#1217): the
## live STOP door and caption while the run works, the dimmed STOPPING door,
## and the STOPPED AT landing. Writes a PNG per pose into `res://shots/`.
##
##   xvfb-run -a godot --path . --script res://tools/advance_stop_shots.gd

const SEED := 1217

var scene = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(4)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Advance Stop Evidence", "generated", "", SEED)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	league.show_season(season)
	await _frames(3)
	var screen = league.screen
	var current := str(season.save.current_date())
	var target := FixtureCalendar.add_days(current, 40)
	screen.mode = LeagueScreen.MODE_CALENDAR
	screen.state.month = target.substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.refresh()
	await _shot("advance_1217_calendar_ready")
	screen.click(LeagueBusy.ADVANCE)
	await _frames(2)
	LeagueBusy.tick(screen, 0.0)
	screen.refresh()
	await _shot("advance_1217_running", 1)
	print("ADV running busy=%s label=%s caption=%s" % [screen.busy,
		_item(screen, LeagueBusy.ADVANCE), _caption(screen)])
	screen.click(LeagueBusy.ADVANCE)
	await _frames(1)
	screen.refresh()
	print("ADV stopping busy_stop=%s label=%s" % [screen.busy_stop,
		_item(screen, LeagueBusy.ADVANCE)])
	await _shot("advance_1217_stopping", 0)
	LeagueBusy.run_to_end(screen)
	await _frames(3)
	print("ADV landed date=%s notice=%s mode=%s" % [season.save.current_date(),
		screen.state.advance_notice, screen.mode])
	await _shot("advance_1217_stopped")
	await _phone(league)
	quit()

func _phone(league: LeagueHost) -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(913, 411) * 2
	DisplayServer.window_set_size(Vector2i(913, 411) * 2)
	await _frames(3)
	league.screen.touch = true
	league.screen.ui_scale = 2.0
	var season = league.screen.season
	var current := str(season.save.current_date())
	var target := FixtureCalendar.add_days(current, 30)
	var screen = league.screen
	screen.mode = LeagueScreen.MODE_CALENDAR
	screen.state.month = target.substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.refresh()
	screen.click(LeagueBusy.ADVANCE)
	await _frames(2)
	LeagueBusy.tick(screen, 0.0)
	screen.refresh()
	await _shot("advance_1217_phone_running", 1)
	print("ADV phone running busy=%s label=%s caption=%s" % [screen.busy,
		_item(screen, LeagueBusy.ADVANCE), _caption(screen)])

func _item(screen, id: String) -> String:
	for item in screen.buttons:
		if str(item.get("id", "")) == id:
			return str(item.get("label", ""))
	return ""

func _caption(screen) -> String:
	var adv: Dictionary = screen.current_view().get("advance", {})
	return "%s · %d LEFT" % [str(adv.get("current", "")), int(adv.get("remaining", 0))]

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
