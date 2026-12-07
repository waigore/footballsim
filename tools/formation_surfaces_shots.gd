extends SceneTree

## Evidence capture for #933/#934 follow-up: the preferred-versus-today strip on a
## wide and a narrow window, the manager page's PREFERRED/TODAY rows, and the
## club page's PREFERRED row after a matchday pick the side has adapted for.
##
##   xvfb-run -a godot --path . --script res://tools/formation_surfaces_shots.gd

const SEED := 20261203
const OUT := "res://shots"
const COMP := "CH"
const CLUB := "ENG-BRC1"

var scene = null


func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1600, 900)
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(4)
	scene.menus.close()
	var season := LeagueSeason.create("Formation Surfaces Evidence", "generated", "fixture_days",
		SEED, [COMP], false)
	if season == null:
		print("EXIT no season")
		quit()
		return
	season.advance()
	var fixture := _fixture_for(season, CLUB)
	if fixture.is_empty():
		print("EXIT no pending fixture for %s" % CLUB)
		quit()
		return
	LineupSelection.apply_all()
	PLRepository.shared().invalidate()
	var team := TeamData.get_team(CLUB)
	var preferred := str(team.get("preferred_formation", ""))
	var chosen := str(team.get("formation", ""))
	print("PICK club=%s preferred=%s chosen=%s switched=%s" % [CLUB, preferred, chosen,
		chosen != preferred])
	await _pose_briefing(season, fixture, 1600, 900)
	await _pose_briefing(season, fixture, 390, 780)
	await _pose_club(CLUB)
	await _pose_manager(CLUB)
	print("EXIT done")
	quit()


func _fixture_for(season: LeagueSeason, club_id: String) -> Dictionary:
	for fx in season.record.fixtures.pending_upto("2027-06-01"):
		if str(fx["home_club_id"]) == club_id or str(fx["away_club_id"]) == club_id:
			return fx
	return {}


func _pose_briefing(season: LeagueSeason, fixture: Dictionary, vw: int, vh: int) -> void:
	var narrow := vw < 800
	root.size = Vector2i(vw, vh)
	scene.dev.ui_scale = 0.0
	scene.hud_scale = 1.0
	scene.chrome_scale = 1.0
	scene.touch = narrow
	scene._sync_overlay_scale()
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	season.save.set_date(str(fixture["kickoff"]))
	season.save.set_matchday(int(fixture["matchday"]))
	league.show_season(season)
	await _frames(2)
	var view := PreMatchModel.build(str(fixture["home_club_id"]), str(fixture["away_club_id"]),
		fixture, season)
	scene.prematch.ask(view, Callable(), Callable())
	await _frames(6)
	if scene.prematch.screen != null:
		scene.prematch.screen.settle()
	await _frames(3)
	var side = scene.prematch.screen.screen._sides[0]
	print("STRIP %dx%d open=%s text=%s" % [vw, vh, scene.prematch.is_open(),
		(side._strip as Label).text])
	await _shot("formations_strip_narrow" if narrow else "formations_strip_wide")
	scene.prematch.close()
	await _frames(2)


func _pose_club(club: String) -> void:
	if scene.wiki_host == null:
		print("SHOT club skipped (no wiki host)")
		return
	root.size = Vector2i(1600, 900)
	scene.dev.ui_scale = 0.0
	scene.hud_scale = 1.0
	scene.chrome_scale = 1.0
	scene.touch = false
	scene.wiki_host.screen.touch = false
	scene.wiki_host.sync_scale()
	await _frames(3)
	scene.wiki_host.open_page_over_league(WikiModel.TEAM, club)
	await _frames(4)
	scene.wiki_host.screen.body.scroll_to(0.0)
	await _frames(3)
	print("CLUB kv=%s" % JSON.stringify(_kv(WikiModel.page(WikiModel.TEAM, club))))
	await _shot("formations_club_page")
	scene.wiki_host.close()
	await _frames(2)


func _pose_manager(club: String) -> void:
	if scene.wiki_host == null:
		print("SHOT manager skipped (no wiki host)")
		return
	scene.dev.ui_scale = 0.0
	scene.wiki_host.screen.touch = false
	scene.wiki_host.sync_scale()
	await _frames(3)
	scene.wiki_host.open_page_over_league(WikiModel.MANAGER, club)
	await _frames(4)
	scene.wiki_host.screen.body.scroll_to(0.0)
	await _frames(3)
	print("MANAGER kv=%s" % JSON.stringify(_kv(WikiModel.page(WikiModel.MANAGER, club))))
	await _shot("formations_manager_page")
	scene.wiki_host.close()
	await _frames(2)


func _kv(page: Dictionary) -> Array:
	var out: Array = []
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "kv":
			out.append_array(block.get("items", []))
	return out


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
