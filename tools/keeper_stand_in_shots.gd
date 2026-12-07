extends SceneTree

## Evidence capture for the stand-in keeper (#792): the club page's squad row
## and the pre-match briefing when a club has no fit keeper.
##
##   xvfb-run -a godot --path . --script res://tools/keeper_stand_in_shots.gd

const SEED := 7920
const OUT := "res://shots"

var scene = null


func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1600, 900)
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(4)
	scene.menus.close()
	var season := LeagueSeason.create("Stand-in Keeper Evidence", "generated", "fixture_days",
		SEED, ["PL"], false)
	if season == null:
		print("EXIT no season")
		quit()
		return
	season.advance()
	season.advance()
	var fixture: Dictionary = {}
	for fx in season.record.fixtures.pending_upto("2027-06-01"):
		fixture = fx
		break
	if fixture.is_empty():
		print("EXIT no pending fixture")
		quit()
		return
	var club := str(fixture["home_club_id"])
	var date := str(fixture["kickoff"])
	var ruled := 0
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? AND role = 'GK';", [club]):
		SeasonAvailability.injure(str(row.get("id", "")), club, date, "knock", 21, 1.0)
		ruled += 1
	PLRepository.shared().invalidate()
	LineupSelection.apply(club)
	PLRepository.shared().invalidate()
	var team := TeamData.get_team(club)
	var nominated: Variant = KeeperNomination.pick(team.get("starters", []))
	print("STANDIN club=%s ruled=%d keeper=%s role=%s" % [club, ruled,
		str((nominated as Dictionary).get("name", "")) if nominated is Dictionary else "",
		str((nominated as Dictionary).get("role", "")) if nominated is Dictionary else ""])
	await _pose_club(club)
	await _pose_briefing(season, fixture)
	print("EXIT done")
	quit()


func _pose_club(club: String) -> void:
	if scene.wiki_host == null:
		print("SHOT club skipped (no wiki host)")
		return
	scene.dev.ui_scale = 0.0
	scene.hud_scale = 1.0
	scene.chrome_scale = 1.0
	scene.touch = false
	scene.wiki_host.screen.touch = false
	scene.wiki_host.sync_scale()
	await _frames(3)
	scene.wiki_host.open_page(WikiModel.TEAM, club)
	await _frames(4)
	var screen = scene.wiki_host.screen
	var at := -1.0
	var rows := 0
	for row in screen.body.rows():
		if str(row.get("text", "")) == "SQUAD":
			at = (row["rect"] as Rect2).position.y
			rows += 1
	if at >= 0.0:
		screen.body.scroll_to(maxf(at - 24.0, 0.0))
		await _frames(3)
	print("CLUB squad_rows=%d at=%.1f scroll=%.1f" % [rows, at, screen.body.scroll])
	await _shot("keeper_stand_in_club")
	scene.wiki_host.close()
	await _frames(2)


func _pose_briefing(season: LeagueSeason, fixture: Dictionary) -> void:
	scene.dev.ui_scale = 0.0
	scene.hud_scale = 1.0
	scene.chrome_scale = 1.0
	scene.touch = false
	scene._sync_overlay_scale()
	await _frames(2)
	var league: LeagueHost = scene.menus.league
	season.save.set_date(str(fixture["kickoff"]))
	season.save.set_matchday(int(fixture["matchday"]))
	league.show_season(season)
	await _frames(2)
	season.set_watch(str(fixture["id"]), true)
	league.screen.refresh()
	league.screen.click("fixture:" + str(fixture["id"]))
	await _frames(5)
	scene.prematch.sync(Transform2D.IDENTITY, 1.0, false)
	await _frames(3)
	var shown := ""
	if scene.prematch.screen != null:
		shown = str(scene.prematch.screen.view.get("home_stand_in", ""))
	print("BRIEFING open=%s stand_in_home=%s kick=%s" % [scene.prematch.is_open(), shown,
		str(scene.prematch.screen.view.get("kick", "")) if scene.prematch.screen != null else ""])
	await _shot("keeper_stand_in_prematch")


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	await _frames(6)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, name]))
	print("SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])
