extends SceneTree

## Evidence capture for the squad-list quotas (#539): a club over its ceiling
## reads PROVISIONAL, the projection line names the lapsed exemptions, and the
## UNLIST repair door is on the provisional club's player page.
##
##   godot --path . --script res://tools/squad_quota_shots.gd -- \
##     --design=1600x900 --scale=1 --touch=0
##   godot --path . --script res://tools/squad_quota_shots.gd -- \
##     --design=913x411 --scale=2 --touch=1

const SEED := 5391
const OPEN_DATE := "2026-11-01"
const WINTER_DATE := "2027-01-15"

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
	var season := LeagueSeason.create("Quota Evidence", "generated", "fixture_days", SEED,
		["PL"], false)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	_fill(club, MarketLists.SLOTS)
	_exempt_boy(club)
	print("BEFORE ", club, " state=", MarketRegistration.state_of(club, "PL"),
		" used=", MarketLists.slots_used(club, "PL"),
		" projection=", JSON.stringify(MarketLists.projection(club, "PL")))
	season.save.set_date(OPEN_DATE)
	scene.menus.close()
	await _frames(3)
	scene.wiki_host.open_page(WikiModel.TEAM, club)
	await _frames(5)
	_scroll_to("SQUAD LIST", 60.0)
	await _frames(3)
	await _shot("issue539_projection_%s" % tag)
	MarketLists.submit(club, "PL", WINTER_DATE)
	print("STATE ", club, " = ", MarketRegistration.state_of(club, "PL"),
		" used=", MarketLists.slots_used(club, "PL"))
	season.save.set_date(WINTER_DATE)
	await _frames(3)
	scene.wiki_host.open_page(WikiModel.TEAM, club)
	await _frames(5)
	_scroll_to("SQUAD LIST", 60.0)
	await _frames(3)
	await _shot("issue539_provisional_%s" % tag)
	var player := _repair_target(club)
	if player != "":
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		_scroll_to("CONTRACT", 250.0)
		await _frames(3)
		await _shot("issue539_repair_door_%s" % tag)
		WikiScreenInput._unlist(scene.wiki_host.screen, player)
		await _frames(4)
		print("AFTER UNLIST ", player, " = ",
			str(MarketRegistration.row(player, "PL").get("state", "")),
			" state=", MarketRegistration.state_of(club, "PL"))
		scene.wiki_host.open_page(WikiModel.TEAM, club)
		await _frames(5)
		_scroll_to("SQUAD LIST", 60.0)
		await _frames(3)
		await _shot("issue539_unlisted_%s" % tag)
	var slug := season.save.slug
	season.close()
	LeagueSaveCatalog.remove(slug)
	print("EXIT done")
	quit()


func _fill(club_id: String, want: int) -> void:
	var used := MarketLists.slots_used(club_id, "PL")
	while used < want:
		var rider := str(PLDatabase.row(
			"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' AND p.age >= 21 "
			+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
			+ "WHERE competition_id = 'PL') ORDER BY p.id LIMIT 1;", [club_id]).get("id", ""))
		if rider == "":
			return
		PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
			[club_id, rider])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, 'PL', ?, 'permanent', 'registered', '', '', 0, 0);",
			[rider, club_id])
		used += 1


func _exempt_boy(club_id: String) -> void:
	var boy := str(PLDatabase.row(
		"SELECT p.id FROM player p WHERE p.club_id <> ? AND p.club_id <> '' "
		+ "AND p.id NOT IN (SELECT player_id FROM player_registration "
		+ "WHERE competition_id = 'PL') ORDER BY p.id LIMIT 1;", [club_id]).get("id", ""))
	if boy == "":
		return
	PLDatabase.execute(
		"UPDATE player SET age = 20, date_of_birth = '2005-12-01' WHERE id = ?;", [boy])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
		+ "kind, state, reason, deal_id, season_index, u21_exempt) "
		+ "VALUES (?, 'PL', ?, 'youth', 'registered', '', '', 0, 1);", [boy, club_id])


func _repair_target(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = 'PL' "
		+ "AND state = 'registered' AND u21_exempt = 0 ORDER BY player_id LIMIT 1;",
		[club_id]).get("player_id", ""))


func _parse_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--design="):
			var parts := raw.substr(9).split("x")
			design = Vector2i(int(parts[0]), int(parts[1]))
		elif raw.begins_with("--scale="):
			scale = int(raw.substr(8))
		elif raw == "--touch=1":
			touch = true


func _shot(name: String) -> void:
	await _frames(3)
	var img := root.get_texture().get_image()
	if img == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT ", name)


func _scroll_to(section: String, offset: float) -> void:
	var screen = scene.wiki_host.screen
	if screen == null or screen.body == null:
		return
	for row in screen.body.rows():
		if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
			continue
		var rect: Rect2 = row.get("rect", Rect2())
		screen.body.scroll_to(maxf(rect.position.y - offset, 0.0))
		break


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame
