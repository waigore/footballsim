extends SceneTree

## Evidence capture for the watched knockout decider (#702).
##
## Boots the real game scene, settles the Community Shield final on kicks, and
## writes the match report and the cup bracket that read it into `res://shots/`.
## Run it on a display (or `xvfb-run`); a headless run has no frame to read back.
##
##   xvfb-run -a godot --path . --script res://tools/knockout_shots.gd

var scene = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Knockout Evidence", "generated", "fixture_days",
		702, ["PL"], true)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND stage = 'F' LIMIT 1;")
	var tie := LeagueCupTie.record_auto(season, fx, 1, 1)
	var pens: Vector2i = tie.get("pens", Vector2i(-1, -1))
	season.record.report.save_result(str(fx["id"]), 1, 1, str(fx["home_club_id"]),
		str(fx["away_club_id"]), null, "CS", pens.x, pens.y,
		bool(tie.get("extra_time", false)), str(tie.get("winner", "")))
	LeagueCupState.after_played(season, fx)
	league.show_season(season)
	await _frames(3)
	await _shot("knockout_hub")
	league.screen.pages.show_report(str(fx["id"]))
	await _shot("knockout_report_pens")
	print("EXIT pens=", pens, " winner=", str(tie.get("winner", "")))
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