extends "res://tools/shots/harness.gd"

## Evidence capture for #514: the league table as a Control tree. Shoots the
## four screens the table slice touches at the desktop sheet (1600 x 900): the
## hub, the table, the calendar and the encyclopedia's league page.
##
##   xvfb-run -a godot --path . --script res://tools/shots/league_control_shots.gd

func _initialize() -> void:
	boot()
	root.size = Vector2i(1600, 900)
	await _frames(4)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Table Evidence", "generated", "fixture_days", 2026)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	var guard := 0
	while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
		season.advance()
		guard += 1
	league.show_season(season)
	await _frames(4)
	await _shot("issue514_table_hub_1600", 4)
	league.screen.click("table")
	await _shot("issue514_table_full_1600", 4)
	league.screen.click("tbl:mode:compact")
	await _shot("issue514_table_compact_1600", 4)
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	league.screen.click("calendar")
	await _shot("issue514_table_calendar_1600", 4)
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	league.screen.pages.close()
	await _frames(3)
	scene.menus.close()
	await _frames(2)
	scene.wiki_host.open_page(WikiModel.LEAGUE, "")
	await _frames(4)
	await _shot("issue514_table_encyclopedia_1600", 4)
	print("EXIT season=", season.save.slug)
	quit()
