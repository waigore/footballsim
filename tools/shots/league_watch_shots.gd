extends "res://tools/shots/harness.gd"

## Evidence capture for issue #100: Continue opens the watched fixture, and a
## watched match the player walks out of is finished at speed and saved.
##
## Boots the real game scene, builds a generated season, flags one fixture,
## shoots the hub with `CONTINUE OPENS THE NEXT WATCH`, opens it with Continue,
## leaves with MENU, shoots the hub while the match finishes, then shoots the
## saved result and its report. Writes a PNG per pose into `res://shots/`.
## Run it on a display (or under `xvfb-run`); a headless run has no frame to
## read back.
##
##   xvfb-run -a godot --path . --script res://tools/shots/league_watch_shots.gd

func _initialize() -> void:
	boot()
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Watch Evidence", "generated", "fixture_days", 2026)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	league.show_season(season)
	var plan: Array = league.screen.current_view()["plan"]
	var held := str(plan[0]["id"])
	league.screen.click("toggle:" + held)
	await _shot("issue-100-hub-watch")
	print("HUB pending=", held, " watch chip=", int(league.screen.current_view()["plan"][0]["watched"]))
	league.screen.click("continue")
	_kick_briefing()
	await _frames(2)
	print("CONTINUE viewer paused=", scene.paused, " home=", scene.home_id, " away=", scene.away_id,
		" watching=", season.watching_fixture)
	await _shot("issue-100-viewer")
	# Leave before full time: the hub comes back and the match finishes behind it.
	scene.menus.open_menu()
	await _frames(2)
	print("LEAVE settling=", league.watch.settling(), " hub finishing=", league.screen.current_view().get("settling", false))
	await _shot("issue-100-finishing")
	var guard := 0
	while league.watch.settling() and guard < 40000:
		league.watch.tick()
		guard += 1
	var stored: Dictionary = season.report(held)
	print("FINISHED slices=", guard, " settling=", league.watch.settling(), " played=", stored["played"],
		" score=", stored["score"])
	await _shot("issue-100-hub-result")
	league.screen.pages.show_report(held)
	await _shot("issue-100-report")
	print("EXIT ok fixture=", held)
	quit()

## Every watched match now opens the pre-match briefing first (#157): kick it off
## so the pose this tool captures is the match, not the briefing.
func _kick_briefing() -> void:
	if scene.prematch != null and scene.prematch.is_open():
		scene.prematch.screen.click("kick")
