extends SceneTree

## Evidence capture for #454: a moved player's CAREER BY CLUB and TRANSFER
## HISTORY blocks, and the former club's TRANSFERS spell.
##
##   godot --path . --script res://tools/market_history_shots.gd -- \
##     --design=1600x900 --scale=1 --touch=0
##   godot --path . --script res://tools/market_history_shots.gd -- \
##     --design=913x411 --scale=2 --touch=1

const SEED := 4541
const DATE := "2026-08-20"

var scene = null
var design := Vector2i(1600, 900)
var scale := 1
var touch := false
var tag := "desktop"


func _initialize() -> void:
	_parse_args()
	tag = "phone" if touch else "desktop"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = design * scale
	DisplayServer.window_set_size(design * scale)
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var season := LeagueSeason.create("History Evidence", "generated", "fixture_days", SEED,
		["PL"], false)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	scene.menus.close()
	var first := _club_in("PL", 0)
	var middle := _club_in("PL", 1)
	var youth := _club_in("PL", 5)
	var player := _player_at(first)
	var birth := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
		[player]).get("date_of_birth", ""))
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
		[player, youth, _aged(birth, 13), _aged(birth, 17)])
	season.record.report.add_player_line(player, first,
		{"apps": 18, "goals": 7, "assists": 3, "yellow": 2, "red": 0})
	var opened := MarketDeals.propose(season.save, first, middle, player,
		_deal_terms(player), DATE)
	var done := MarketDeals.force(str(opened.get("deal", "")), DATE)
	print("EXIT move=", str(done.get("state", "")), " player=", player,
		" from=", first, " to=", middle)
	season.record.report.add_player_line(player, middle,
		{"apps": 4, "goals": 2, "assists": 1, "yellow": 0, "red": 0})
	scene.wiki_host.open_page(WikiModel.PLAYER, player)
	await _frames(5)
	await _scroll_to("CAREER BY CLUB")
	await _shot("market_history_player_%s" % tag)
	await _scroll_to("TRANSFER HISTORY")
	await _shot("market_history_history_%s" % tag)
	scene.wiki_host.open_page(WikiModel.TEAM, first)
	await _frames(5)
	await _scroll_to("TRANSFERS")
	await _shot("market_history_club_%s" % tag)
	var slug := season.save.slug
	season.close()
	LeagueSaveCatalog.remove(slug)
	quit()


func _scroll_to(section: String) -> void:
	await _frames(2)
	var screen = scene.wiki_host.screen
	if screen == null or screen.body == null:
		return
	screen.body.scroll_to(0.0)
	await _frames(1)
	for row in screen.body.rows():
		if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
			continue
		var rect: Rect2 = row.get("rect", Rect2())
		screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
		break
	await _frames(2)


func _deal_terms(player_id: String) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	return {"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func _club_in(competition_id: String, index: int) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _aged(birth: String, years: int) -> String:
	return FixtureCalendar.add_years(birth, years)


func _parse_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--design="):
			var parts := raw.substr(9).split("x")
			design = Vector2i(int(parts[0]), int(parts[1]))
		elif raw.begins_with("--scale="):
			scale = maxi(int(raw.substr(8)), 1)
		elif raw == "--touch=1":
			touch = true


func _shot(name: String) -> void:
	await _frames(3)
	var img := root.get_texture().get_image()
	if img == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
