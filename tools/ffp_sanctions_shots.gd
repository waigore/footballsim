extends SceneTree

## Evidence capture for issue #775: FFP sanctions spell-out. Boots the real game,
## builds a generated season, forces a club into breach and settles its points,
## then shoots the transfer hub (affected screen: league-hub) and the club page's
## FINANCES block with EMBARGO, PENDING and CLEAR PENDING (encyclopedia).
##
##   xvfb-run -a godot --path . --script res://tools/ffp_sanctions_shots.gd

const SEED := 7751

var scene = null


func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var season := LeagueSeason.create("FFP Sanction Evidence", "generated", "fixture_days", SEED,
		["PL"], false)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	scene.menus.league.show_season(season)
	await _frames(4)
	await _shot("issue-775-league-hub")
	season.save.set_season(1, "2027-28")
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount, counterparty) "
		+ "VALUES (1, '2026-08-15', ?, 'amortisation', 200000000, 'breach');", [club_id])
	MarketFFPSanctions.settle(season.save, "2027-06-01")
	PLRepository.shared().invalidate()
	scene.wiki_host.open_page_over_league(WikiModel.TEAM, club_id)
	await _frames(5)
	_scroll_to("FINANCES", 120.0)
	await _frames(3)
	await _shot("issue-775-team-finances")
	print("EXIT club=", club_id, " embargo=", MarketFFPMeasure.embargoed(club_id),
		" pending=", MarketFFPSanctions.pending_points(club_id),
		" headroom=", MarketFFPMeasure.headroom(club_id))
	var slug := season.save.slug
	season.close()
	LeagueSaveCatalog.remove(slug)
	quit()


func _scroll_to(section: String, offset: float) -> void:
	var screen = scene.wiki_host.screen
	if screen == null or screen.body == null:
		return
	screen.body.touch = screen.touch
	for row in screen.body.rows():
		if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
			continue
		var rect: Rect2 = row.get("rect", Rect2())
		screen.body.scroll_to(maxf(rect.position.y - offset, 0.0))
		break


func _shot(name: String) -> void:
	await _frames(3)
	var tex := root.get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	var img := tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT ", name)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
