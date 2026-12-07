extends "res://tools/shots/harness.gd"

## Evidence capture for the product-wide sheet chrome (#163): BACK top-left on
## every sheet, CONTINUE / KICK OFF top-right, the table's two readings in its
## bottom bar, and BACK on the podium.
##
## Boots the real game, builds a generated season, plays two matchdays, and walks
## every surface the issue names on a desktop window and at handheld scale.
## Writes a PNG per pose into `res://shots/` and prints each pose's chrome
## geometry so the evidence page carries numbers as well as pixels.
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/sheet_chrome_shots.gd

const SEED := 1630

var league: LeagueHost = null

func _initialize() -> void:
	boot()
	await _frames(3)
	league = scene.menus.league
	# Settings and the fixture picker are menu-side sheets: shoot them cold, the
	# way a player reaches them, before a season is open.
	scene.menus.open_settings()
	await _shot_with("issue163_settings", func() -> void: _report("issue163_settings"), 6)
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	await _shot_with("issue163_settings_phone", func() -> void: _report("issue163_settings_phone"), 6)
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()
	scene.menus.open_menu()
	scene.open_select(true)
	await _shot_with("issue163_picker", func() -> void: _report("issue163_picker"), 6)
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	await _shot_with("issue163_picker_phone", func() -> void: _report("issue163_picker_phone"), 6)
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()
	scene._close_select()
	scene.menus.close()
	var season := LeagueSeason.create("Chrome Evidence", "generated", "fixture_days", SEED)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	# Two played matchdays, so the report, the roundup and the table all have rows.
	season.advance()
	var played: Array = season.advance().get("played", [])
	league.show_season(season)
	await _shot_with("issue163_hub", func() -> void: _report("issue163_hub"), 6)

	league.screen.click("table")
	await _shot_with("issue163_table", func() -> void: _report("issue163_table"), 6)
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	league.screen.click("calendar")
	await _shot_with("issue163_calendar", func() -> void: _report("issue163_calendar"), 6)
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	league.screen.click("system")
	await _shot_with("issue163_system", func() -> void: _report("issue163_system"), 6)
	league.screen.click("back")
	LeagueBusy.tick(league.screen)

	# A settled fixture, then the whole matchday as a roundup.
	if not played.is_empty():
		var first: Dictionary = played[0]
		league.screen.pages.show_report(str((first.get("fixture", {}) as Dictionary).get("id", "")))
		await _shot_with("issue163_report", func() -> void: _report("issue163_report"), 6)
		var reports: Array = []
		for entry in played:
			reports.append(season.report(str((entry.get("fixture", {}) as Dictionary).get("id", ""))))
		league.screen.pages.show_roundup(reports)
		await _shot_with("issue163_roundup", func() -> void: _report("issue163_roundup"), 6)
		league.screen.click("back")
	LeagueBusy.tick(league.screen)

	# The pre-match briefing, desktop and phone.
	var fixture: Dictionary = {}
	for fx in season.record.fixtures.pending_upto("2027-06-01"):
		fixture = fx
		break
	if not fixture.is_empty():
		season.set_watch(str(fixture["id"]), true)
		league.screen.refresh()
		league.screen.click("fixture:" + str(fixture["id"]))
		# SKIP holds the briefing: a ten-second auto-advance would start the match
		# while the next pose is being captured.
		scene.prematch.screen.hold()
		await _shot_with("issue163_prematch", func() -> void: _report("issue163_prematch"), 6)
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
		scene._sync_overlay_scale()
		await _shot_with("issue163_prematch_phone", func() -> void: _report("issue163_prematch_phone"), 6)
		scene.prematch.close()
		scene.dev.ui_scale = 0.0
		scene._sync_overlay_scale()
		if not scene.menus.league_active():
			league.show_season(season)

	# The hub and the table at handheld scale.
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	league.screen.refresh()
	await _shot_with("issue163_hub_phone", func() -> void: _report("issue163_hub_phone"), 6)
	league.screen.click("table")
	await _shot_with("issue163_table_phone", func() -> void: _report("issue163_table_phone"), 6)
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()

	# Season complete: the podium carries its own BACK.
	season.save.set_status("complete")
	season.save.reload()
	league.show_season(season)
	await _shot_with("issue163_podium", func() -> void: _report("issue163_podium"), 6)
	print("EXIT season=", season.save.slug)
	quit()

## The corners each pose actually laid out, so the page can cite numbers.
func _report(name: String) -> void:
	var out: Array = []
	if league != null and league.screen != null and scene.menus.league_active():
		out.append("mode=" + str(league.screen.mode))
		for item in league.screen.buttons:
			var id := str(item["id"])
			if id == "back" or id == "continue" or id == "kick" or id.begins_with("tbl:mode:"):
				out.append("%s=%s" % [id, str(item["rect"])])
	if scene.prematch != null and scene.prematch.screen != null and scene.prematch.screen.is_open():
		var pre: PreMatchScreen = scene.prematch.screen
		for b in pre.layout(pre.design_vp())["buttons"]:
			out.append("prematch:%s=%s" % [str(b["id"]), str(b["rect"])])
	print("CHROME ", name, " ", " ".join(PackedStringArray(out)))
