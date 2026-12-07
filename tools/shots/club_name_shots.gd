extends "res://tools/shots/harness.gd"

## Desktop evidence for the full club name on every table surface (#407).
##
## Boots the real game scene on a 1600x900 sheet, builds a generated season so
## the tables carry a live record, and shoots the four catalogue screens this
## change touches: the league table (compact and full), the calendar, the hub
## and the encyclopedia's league page.
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/club_name_shots.gd

const SEED := 4070

var league: LeagueHost = null

func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	boot()
	await _frames(3)
	league = scene.menus.league
	await _league()
	await _wiki()
	await _phone()
	print("EXIT window=%s" % str(DisplayServer.window_get_size()))
	quit()

func _phone() -> void:
	root.size = Vector2i(914, 411)
	await _frames(3)
	scene.dev.ui_scale = 0.0
	scene.hud_scale = 1.0
	scene.chrome_scale = 1.0
	scene.touch = true
	scene.menus.sync(Transform2D.IDENTITY, 1.0, scene.touch)
	if scene.wiki_host != null:
		scene.wiki_host.screen.touch = scene.touch
		scene.wiki_host.sync_scale()
	await _frames(3)
	var season := LeagueSeason.open(LeagueSave.current.slug if LeagueSave.current != null else "")
	if season != null:
		league.show_season(season)
		await _frames(2)
		LeagueDoors.open_table(league.screen)
		league.screen.book.table.mode = LeagueTableView.COMPACT
		league.screen.refresh()
		await _shot("issue407_table_phone", 5)
		league.close()
		await _frames(2)
	scene.wiki_host.open_page(WikiModel.LEAGUE, "")
	await _shot("issue407_encyclopedia_phone", 5)
	scene.wiki_host.close()
	await _frames(2)

func _league() -> void:
	var season := LeagueSeason.create("Club Names", "generated", "fixture_days", SEED)
	if season == null:
		print("SKIP league (no season)")
		return
	var guard := 0
	while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
		season.advance()
		guard += 1
	league.show_season(season)
	await _shot("issue407_hub", 5)
	LeagueDoors.open_table(league.screen)
	league.screen.book.table.mode = LeagueTableView.FULL
	league.screen.refresh()
	await _shot("issue407_table_full", 5)
	league.screen.book.table.mode = LeagueTableView.COMPACT
	league.screen.refresh()
	await _shot("issue407_table_compact", 5)
	LeagueDoors.open_calendar(league.screen)
	await _shot("issue407_calendar", 5)
	league.close()
	await _frames(2)

func _wiki() -> void:
	scene.menus.close()
	scene.wiki_host.open_page(WikiModel.LEAGUE, "")
	await _shot("issue407_encyclopedia", 5)
	scene.wiki_host.screen.body.scroll_to(760.0)
	await _shot("issue407_encyclopedia_results", 5)
	scene.wiki_host.close()
	await _frames(2)
