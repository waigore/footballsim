extends RefCounted

## league shot scenarios: the former per-theme drivers, one inner class
## each. `run.gd --theme <id>` instantiates `<id>` and awaits `_initialize`.


class league_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the god-mode season surfaces.
	##
	## Boots the real game scene, builds a generated season, walks the hub, the
	## table, the calendar, a roundup, a single report and the podium, and writes a
	## PNG per pose into `res://shots/`. Run it on a display (or `xvfb-run`) — a
	## headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_shots
	##
	## The season it creates lives in `user://saves` like any other save.


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _shot("league_wizard")
		league.close()
		var season := LeagueSeason.create("Evidence Season", "generated", "fixture_days", 2026,
			["PL"], true, [], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		# Eight rounds so the table has a shape worth reading.
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		print("DBG layer=", league.layer.visible, " screen=", league.screen.visible, " mode=", league.screen.mode, " open=", league.is_open(), " scale=", league.screen.ui_scale)
		await _shot("league_hub")
		league.screen.click("table")
		await _shot("league_table")
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		league.screen.click("rules:open")
		await _shot("league_rules")
		league.screen.click("rules:rank:up")
		league.screen.click("rules:cup:FAC")
		await _shot("league_rules_what_if")
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
		scene._sync_overlay_scale()
		league.screen.refresh()
		await _shot("league_rules_phone")
		scene.dev.ui_scale = 0.0
		scene._sync_overlay_scale()
		league.screen.refresh()
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		league.screen.click("calendar")
		await _shot("league_calendar")
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		league.screen.click("continue")
		await _shot("league_roundup")
		if league.screen.mode == LeagueScreen.MODE_REPORT:
			var first := ""
			for report in league.screen.state.roundup:
				first = str(report["fixture"]["id"])
				break
			if first != "":
				league.screen.pages.show_report(first)
				await _shot("league_report")
			league.screen.click("back")
		LeagueBusy.tick(league.screen)
		# Finish the season for the podium.
		guard = 0
		while season.save.status() != "complete" and guard < 400:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("league_podium")
		print("EXIT season=", season.save.slug, " champion=", str(season.summary().get("champion", {}).get("club", "")))
		quit()

class league_table_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the league table's full reading (#72/#73/#74).
	##
	## Boots the real game scene, builds a generated season, plays eight rounds so
	## the table has a shape, then shoots:
	##
	##   * the full table on a desktop sheet (every overall, home and away column),
	##   * the same table sorted by goals scored (official places unchanged),
	##   * the compact reading after the mode door,
	##   * the full table in the phone-landscape design space (every column inside
	##     the row) and the phone portrait before/after a sideways drag.
	##
	## Writes a PNG per pose into `res://shots/` and prints the geometry it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_table_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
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
		await _shot("issue72_hub", 4)
		# The desktop sheet opens on the full reading.
		league.screen.click("table")
		await _shot("issue72_full_desktop", 4)
		_print_table(league, "desktop full")
		var sorted_head := _head(league.screen, "tbl:sort:gf")
		if sorted_head.size() > 0:
			league.screen.click("tbl:sort:gf")
			await _shot("issue72_full_sorted_by_gf", 4)
			_print_table(league, "desktop full sorted by GF")
			league.screen.click("tbl:sort:gf")
		# Compact reading on the same sheet.
		league.screen.click("tbl:mode:compact")
		await _shot("issue72_compact_desktop", 4)
		print("COMPACT heads=", _heads(league.screen))
		league.screen.click("tbl:mode:full")
		# Phone landscape: the overlay scale shrinks the design space, every column
		# still has to sit inside the row.
		await _width(league, 873.0)
		await _shot("issue73_phone_landscape_full", 4)
		_print_geometry(league, "phone landscape")
		# Phone portrait: the full table is wider than the window; one sideways drag
		# reaches the home and away columns.
		DisplayServer.window_set_size(Vector2i(900, 1600))
		await _frames(6)
		await _width(league, 450.0)
		await _shot("issue73_phone_portrait_left", 4)
		_print_geometry(league, "phone portrait")
		_drag(league, Vector2(400.0, 300.0), Vector2(120.0, 300.0))
		await _shot("issue73_phone_portrait_panned", 4)
		print("HSCROLL ", league.screen.body.hscroll, " of ", league.screen.body.max_hscroll())
		print("EXIT season=", season.save.slug)
		quit()

	## Give the league surface a design width by scaling the whole layer, then lay
	## the sheet out again for that space.
	func _width(league: LeagueHost, design_width: float) -> void:
		var scale := maxf(league.screen.size.x / design_width, 1.0)
		scene.hud_scale = scale
		league.sync(Transform2D.IDENTITY.scaled(Vector2(scale, scale)), scale, false)
		league.screen.refresh()
		await _frames(3)
		print("DESIGN VP ", league.screen.design_vp(), " window ", league.screen.size, " scale ", scale)

	## The table pose's numbers: what a player can see without swiping.
	func _print_geometry(league: LeagueHost, label: String) -> void:
		var screen: LeagueScreen = league.screen
		var view = screen.sheets.book.table
		var widest := 0.0
		for item in screen.buttons:
			if str(item["kind"]) == "table_row":
				widest = maxf(widest, (item["rect"] as Rect2).end.x)
		print("%s: mode=%s row_right=%.0f window=%.0f hscroll=%.0f of %.0f" % [
			label, view.mode, widest, screen.design_vp().x, screen.body.hscroll,
			screen.body.max_hscroll()])
		print("  heads=", _heads(screen))

	func _heads(screen: LeagueScreen) -> int:
		var out := 0
		for item in screen.buttons:
			if str(item["kind"]) == "head":
				out += 1
		return out

	func _head(screen: LeagueScreen, id: String) -> Dictionary:
		for item in screen.buttons:
			if str(item["id"]) == id:
				return item
		return {}

	func _print_table(league: LeagueHost, label: String) -> void:
		var screen: LeagueScreen = league.screen
		print("TABLE ", label, " mode=", screen.sheets.book.table.mode, " sort=", screen.sheets.book.table.order.key,
			" dir=", screen.sheets.book.table.order.dir)
		var lines: Array = []
		for item in screen.buttons:
			if str(item["kind"]) != "table_row":
				continue
			var row: Dictionary = item["row"]
			lines.append("#%d %s P%d GF%d GA%d GD%+d H%d/%d/%d A%d/%d/%d pts%d" % [
				int(row["position"]), str(row["club_abbr"]), int(row["played"]), int(row["gf"]),
				int(row["ga"]), int(row["gf"]) - int(row["ga"]), int(row["home_won"]),
				int(row["home_drawn"]), int(row["home_lost"]), int(row["away_won"]),
				int(row["away_drawn"]), int(row["away_lost"]), int(row["points"])])
		for i in range(mini(lines.size(), 6)):
			print("  ", lines[i])

	## A finger drag through the same handler the game uses.
	func _drag(league: LeagueHost, from: Vector2, to: Vector2, steps: int = 8) -> void:
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		league.handle_input(down, from)
		var p := from
		for i in range(1, steps + 1):
			p = from.lerp(to, float(i) / float(steps))
			var motion := InputEventMouseMotion.new()
			motion.position = p
			league.handle_input(motion, p)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		league.handle_input(up, p)

class league_fixture_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #167: fixture names, under-team events with icons,
	## and the league BACK stack.
	##
	## Boots the real game scene, builds a generated season, walks a played day, and
	## writes a PNG per pose into `res://shots/`. Run it on a display (a headless run
	## has no frame to read back):
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_fixture_shots
	##   godot --path . --resolution 913x411 --script res://tools/shots/run.gd -- --theme=league_fixture_shots
	##
	## The second form is the phone-sized design space. The run prints the BACK door
	## it found on each pose (enabled / disabled) beside the shot name.


	const PREFIX := "issue-167"


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("%s Evidence" % PREFIX, "generated", "fixture_days", 167)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		for i in range(6):
			season.advance()
		var day := _played_day(season)
		if day == "":
			print("EXIT no played day")
			quit()
			return
		# Put the clock back on a played day so the hub can show its results; this is
		# a reading pose, not a gameplay step.
		var rows: Array = season.record.fixtures.on(day)
		season.save.set_date(day)
		season.save.set_matchday(int((rows[0] as Dictionary).get("matchday", 1)))
		season.record.report.memo.clear()
		# A hand-added injury, red card and own goal so every mark the row knows is
		# painted: the auto report writes goals, assists and cards, and an own goal
		# only ever comes off the pitch. Their minutes sit after the fixture's own
		# goals, so the stored clips keep their ordinals.
		var extra: Dictionary = rows[0]
		var home_id := str(extra["home_club_id"])
		var away_id := str(extra["away_club_id"])
		season.record.report.add_events([
			{"fixture_id": str(extra["id"]), "minute": 88, "kind": "injury", "player_id": "",
				"club_id": home_id, "detail": "R. Turner"},
			{"fixture_id": str(extra["id"]), "minute": 89, "kind": "red", "player_id": "",
				"club_id": home_id, "detail": "T. Mitchell"},
			# Credited to the side that gained it, as the report must read.
			{"fixture_id": str(extra["id"]), "minute": 90, "kind": "own_goal", "player_id": "",
				"club_id": away_id, "detail": "M. Okafor"},
		])
		season.record.report.save_result(str(extra["id"]), int(extra["home_goals"]),
			int(extra["away_goals"]) + 1, home_id, away_id, null)
		league.show_season(season)
		await _shot_named("hub", func(img: Image) -> String: return "%s-%s" % [PREFIX, "hub"] + ("-phone" if img.get_width() < 1100 else ""), 3)
		screen_pose(league)
		league.screen.click("calendar")
		await _shot_named("calendar", func(img: Image) -> String: return "%s-%s" % [PREFIX, "calendar"] + ("-phone" if img.get_width() < 1100 else ""), 3)
		screen_pose(league)
		var first := ""
		for item in league.screen.buttons:
			if str(item["id"]).begins_with("match:"):
				first = str(item["id"]).substr(6)
				break
		if first == "":
			first = str(extra["id"])
		league.screen.pages.show_report(first)
		await _shot_named("report", func(img: Image) -> String: return "%s-%s" % [PREFIX, "report"] + ("-phone" if img.get_width() < 1100 else ""), 3)
		screen_pose(league)
		league.screen.pages.show_roundup(_reports(season, day))
		await _shot_named("roundup", func(img: Image) -> String: return "%s-%s" % [PREFIX, "roundup"] + ("-phone" if img.get_width() < 1100 else ""), 3)
		screen_pose(league)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		await _frames(2)
		league.screen.click("table")
		await _shot_named("table", func(img: Image) -> String: return "%s-%s" % [PREFIX, "table"] + ("-phone" if img.get_width() < 1100 else ""), 3)
		screen_pose(league)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		await _frames(2)
		print("EXIT day=", day, " mode=", league.screen.mode, " nav=", league.screen.nav.depth())
		quit()

	## A played day with the most event rows, so the columns have something to say.
	func _played_day(season: LeagueSeason) -> String:
		var best := ""
		var most := -1
		for date in season.record.fixtures.dates():
			var played := 0
			var events := 0
			for fx in season.record.fixtures.on(date):
				if str(fx["status"]) != "played":
					continue
				played += 1
				events += season.record.report.events(str(fx["id"])).size()
			if played >= 6 and events > most:
				most = events
				best = str(date)
		return best

	func _reports(season: LeagueSeason, day: String) -> Array:
		var out: Array = []
		for fx in season.record.fixtures.on(day):
			if str(fx["status"]) == "played":
				out.append(season.report(str(fx["id"])))
		return out

	## Print the BACK door the pose laid out: the evidence that the root disables it
	## and a reading keeps it live.
	func screen_pose(league: LeagueHost) -> void:
		var back := "absent"
		for item in league.screen.buttons:
			if str(item["id"]) != "back":
				continue
			back = "disabled" if bool(item.get("disabled", false)) else "enabled"
		print("POSE mode=", league.screen.mode, " back=", back, " nav=", league.screen.nav.depth())

class league_result_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #124: a watched fixture shows its full-time card,
	## and the hub afterwards keeps that day with `FT` and the scores.
	##
	## Boots the real game scene, builds a generated season, marks one fixture to
	## watch, reaches full time, shoots the held FULL TIME card, dismisses it with
	## the key a desktop player reaches for, shoots the hub of the played day and
	## the result's report. Writes a PNG per pose into `res://shots/`. Run it on a
	## display (or under `xvfb-run`); a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_result_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Result Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		var day := str(season.state()["date"])
		var held := str(league.screen.current_view()["plan"][0]["id"])
		league.screen.click("toggle:" + held)
		# The main door settles the day's AUTO fixtures and hands over the watch, so
		# the day ends up mixed: nine results and the match being watched.
		league.screen.click("continue")
		_kick_briefing()
		await _frames(2)
		print("WATCH date=", day, " fixture=", held, " viewer=", scene.home_id, " v ", scene.away_id,
			" paused=", scene.paused)
		await _shot("issue-124-viewer")
		# Park the match a minute short of full time: the whistle is the engine's own.
		scene.engine.half = 2
		scene.engine.clock = 5399.0
		scene.engine.added[1] = 0.0
		var guard := 0
		while scene.engine.phase != "full_time" and guard < 400:
			scene._advance_ticks(600)
			scene._post_tick()
			if scene.engine.phase == "half_time":
				scene.engine.begin_second_half()
			guard += 1
		scene._process(0.016)
		print("WHISTLE phase=", scene.engine.phase, " score=", scene.engine.score,
			" holding=", league.is_holding(), " result_hold=", scene.result_hold,
			" hud=", scene.hud_layer.visible, " paused=", scene.paused)
		# #311: the bar must not offer a replay the season swallows. Read the doors
		# the overlay registered, press `R`, and read the state back.
		await _frames(2)
		print("BAR doors=", _bar_doors())
		var before_seed: int = scene.seeded
		var r_key := InputEventKey.new()
		r_key.keycode = KEY_R
		r_key.pressed = true
		scene._input(r_key)
		await _frames(2)
		print("AFTER R holding=", league.is_holding(), " seed_changed=", scene.seeded != before_seed,
			" league_open=", league.is_open())
		await _shot("issue-124-full-time-card")
		# The key a desktop player reaches for hands the season back.
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = true
		scene._input(key)
		await _frames(2)
		var stored: Dictionary = season.report(held)
		print("HUB date=", season.state()["date"], " holding=", league.is_holding(),
			" hub_open=", league.is_open(), " played=", stored.get("played", false),
			" score=", stored.get("score", []))
		var doors: Array = []
		for item in league.screen.buttons:
			doors.append(str(item["id"]))
		print("HUB doors=", ", ".join(doors))
		await _shot("issue-124-hub-result")
		league.screen.pages.show_report(held)
		await _shot("issue-124-report")
		print("EXIT ok fixture=", held)
		quit()

	## Every watched match now opens the pre-match briefing first (#157): kick it off
	## so the pose this tool captures is the match, not the briefing.
	func _kick_briefing() -> void:
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")

	## Every door the overlay answered with at this pose, in draw order, with the key
	## hint each one printed. A held league result prints none (#311).
	func _bar_doors() -> String:
		var out: Array = []
		for b in scene.hud.buttons:
			out.append("%s/%s" % [str(b["id"]), str(b["hint"])])
		return "[%s]" % ", ".join(PackedStringArray(out))

class league_results_continue_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #180: RESULTS carries the hub's CONTINUE in the
	## hub's corner, and no header door ever covers the page title or its kicker.
	##
	## Boots the real game, builds a generated season with a long name (the name is
	## the hub's title, so a narrow window forces the title into the lane the doors
	## leave), settles a fixture day, then walks the RESULTS sheet at desktop size,
	## at the handheld design scale and in a narrow window. Each pose prints the
	## header geometry it laid out, so the page carries numbers as well as pixels.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=league_results_continue_shots


	const SEED := 1800
	const NAME := "Manchester Derby League"


	var league: LeagueHost = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		league = scene.menus.league
		var season := LeagueSeason.create(NAME, "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		await _shot_with("issue-180-hub-desktop", func() -> void: _report("issue-180-hub-desktop"), 6)
		# CONTINUE settles the day's AUTO fixtures and lands on its results.
		league.screen.click("continue")
		print("RESULTS mode=", league.screen.mode, " rows=", league.screen.state.roundup.size(),
			" day=", _roundup_day())
		await _shot_with("issue-180-results-desktop", func() -> void: _report("issue-180-results-desktop"), 6)

		# Handheld design space: one density point per design unit, 730x411.
		_scale_to(411.0)
		league.screen.refresh()
		await _shot_with("issue-180-results-phone", func() -> void: _report("issue-180-results-phone"), 6)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		await _shot_with("issue-180-hub-phone", func() -> void: _report("issue-180-hub-phone"), 6)

		# A design space narrower than a phone: the title has to fit the lane the
		# doors leave, so this is the stress pose that would paint the name under
		# CONTINUE if the header never fitted it.
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / 240.0
		scene._sync_overlay_scale()
		league.screen.refresh()
		await _shot_with("issue-180-hub-narrow", func() -> void: _report("issue-180-hub-narrow"), 6)
		print("EXIT narrow_vp=", league.screen.design_vp())
		quit()

	func _scale_to(design_h: float) -> void:
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / design_h
		scene._sync_overlay_scale()

	func _roundup_day() -> String:
		if league.screen.state.roundup.is_empty():
			return ""
		return str((league.screen.state.roundup[0].get("fixture", {}) as Dictionary).get("kickoff", ""))

	## The header band each pose actually laid out: the doors, and the fitted title
	## and caption they leave room for.
	func _report(name: String) -> void:
		var vp: Vector2 = league.screen.design_vp()
		var bold: Font = UiChrome.fonts()["bold"]
		var out: Array = ["vp=%s" % vp]
		var cont := LeagueExtra.primary_rect(vp)
		for item in league.screen.buttons:
			if str(item["id"]) in ["back", "continue"]:
				out.append("%s=%s" % [str(item["id"]), str(item["rect"])])
		if league.screen.mode == LeagueScreen.MODE_HUB:
			var st: Dictionary = league.screen.season.state()
			var label: String = FixtureCalendar.day_label(str(st.get("date", "")))
			var rest := " · GW %d · %d OF %d PLAYED" % [int(st.get("matchday", 1)),
				int(st.get("played", 0)), int(st.get("total", 0))]
			var band := LeagueExtra.header_band(vp, bold, NAME, label + rest, cont.size.x + 12.0)
			out.append("title=%s" % str(band["title"]))
			out.append("title_rect=%s" % str(band["title_rect"]))
			out.append("caption_rect=%s" % str(band["caption_rect"]))
		else:
			var caption: String = FixtureCalendar.day_label(_roundup_day())
			var band := LeagueExtra.header_band(vp, bold, "RESULTS", caption, cont.size.x + 12.0)
			out.append("title=%s" % str(band["title"]))
			out.append("title_rect=%s" % str(band["title_rect"]))
			out.append("caption=%s" % str(band["caption"]))
			out.append("caption_rect=%s" % str(band["caption_rect"]))
		print("CHROME ", name, " ", " ".join(PackedStringArray(out)))

class league_club_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #80: a league club row opens the club's team page.
	##
	## Boots the real game scene, builds a generated season, presses a club row on
	## the hub's table column and again on the full TABLE pose, then walks BACK and
	## `✕` to prove the season comes back where it was. Writes a PNG per pose into
	## `res://shots/`. Run it on a display; a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_club_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Club Row Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("issue80_hub")
		# The hub's wide table column: press the club row straight off the hub.
		var hub_row := _row(league.screen)
		print("HUB row ", hub_row)
		league.screen.click(hub_row)
		await _shot("issue80_hub_row_team_page")
		print("OPEN page=", str(scene.wiki_host.screen.current()), " league_open=", league.is_open())
		scene.wiki_host.screen.click("back")
		await _shot("issue80_hub_back")
		print("BACK league_open=", league.is_open(), " mode=", league.screen.mode)
		# The full table: a row there opens the same page and BACK returns to it.
		league.screen.click("table")
		await _shot("issue80_table")
		var table_row := _row(league.screen)
		print("TABLE row ", table_row)
		league.screen.click(table_row)
		await _shot("issue80_table_row_team_page")
		print("OPEN page=", str(scene.wiki_host.screen.current()))
		scene.wiki_host.screen.click("back")
		await _shot("issue80_table_back")
		print("BACK mode=", league.screen.mode)
		# A player from the squad keeps the crumb trail inside the encyclopedia.
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, table_row.substr(5))
		await _shot("issue80_team_page_squad")
		scene.wiki_host.screen.click("close")
		await _shot("issue80_close_back_to_table")
		print("CLOSE mode=", league.screen.mode, " league_open=", league.is_open())
		print("EXIT season=", season.save.slug)
		quit()

	## The first club row on the pose that is showing.
	func _row(screen: LeagueScreen) -> String:
		for item in screen.buttons:
			if str(item["kind"]) == "table_row":
				return str(item["id"])
		return ""

class league_compact_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the compact league table (#102).
	##
	## Boots the real game scene, builds a generated season, plays six rounds so the
	## record has numbers in it, then shoots:
	##
	##   * the wide hub with its side table carrying the whole overall record,
	##   * the TABLE sheet's compact reading on a desktop window,
	##   * the same reading at the phone-landscape design space, where all ten
	##     columns still have to fit inside the row,
	##   * the compact reading sorted by goals scored (the new columns sort).
	##
	## Writes a PNG per pose into `res://shots/` and prints the geometry it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_compact_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Compact Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 6 and guard < 16:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("issue102_hub_wide", 4)
		_print_hub(league)
		# The desktop sheet opens on the full reading; the compact door switches it.
		league.screen.click("table")
		league.screen.click("tbl:mode:compact")
		await _shot("issue102_compact_desktop", 4)
		_print_geometry(league, "desktop compact")
		# Phone landscape: the overlay scale shrinks the design space to 411 units
		# tall, which is where the compact reading is the default.
		await _width(league, 873.0)
		await _shot("issue102_compact_phone_landscape", 4)
		_print_geometry(league, "phone landscape compact")
		# Back to a desktop sheet: a new Compact column is sortable like any other.
		await _width(league, 1280.0)
		league.screen.click("tbl:sort:gf")
		await _shot("issue102_compact_sorted_by_gf", 4)
		print("SORTED heads=", _heads(league.screen), " sort=", league.screen.sheets.book.table.order.key)
		print("EXIT season=", season.save.slug)
		quit()

	## Give the league surface a design width by scaling the whole layer, then lay
	## the sheet out again for that space.
	func _width(league: LeagueHost, design_width: float) -> void:
		var scale := maxf(league.screen.size.x / design_width, 1.0)
		scene.hud_scale = scale
		league.sync(Transform2D.IDENTITY.scaled(Vector2(scale, scale)), scale, false)
		league.screen.refresh()
		await _frames(3)
		print("DESIGN VP ", league.screen.design_vp(), " window ", league.screen.size, " scale ", scale)

	func _print_geometry(league: LeagueHost, label: String) -> void:
		var screen: LeagueScreen = league.screen
		var view = screen.sheets.book.table
		var widest := 0.0
		for item in screen.buttons:
			if str(item["kind"]) == "table_row":
				widest = maxf(widest, (item["rect"] as Rect2).end.x)
		print("%s: mode=%s heads=%d row_right=%.0f window=%.0f hscroll=%.0f of %.0f" % [
			label, view.mode, _heads(screen), widest, screen.design_vp().x,
			screen.body.hscroll, screen.body.max_hscroll()])

	## The hub side table's own row paint: the columns a player sees there.
	func _print_hub(league: LeagueHost) -> void:
		var seen := 0
		for item in league.screen.buttons:
			if str(item["kind"]) == "table_row":
				var places: Dictionary = item["places"]
				if seen == 0:
					var keys: Array = []
					for col in places["cols"]:
						keys.append(str(col["label"]))
					print("HUB columns=", keys, " club_x=", places["club_x"],
						" club_w=", places["club_w"])
				seen += 1
		print("HUB table rows=", seen)

	func _heads(screen: LeagueScreen) -> int:
		var out := 0
		for item in screen.buttons:
			if str(item["kind"]) == "head":
				out += 1
		return out

class league_control_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #514: the league table as a Control tree. Shoots the
	## four screens the table slice touches at the desktop sheet (1600 x 900): the
	## hub, the table, the calendar and the encyclopedia's league page.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_control_shots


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

class league_form_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the table's form reading (DR-20261128-12).
	##
	## Boots the real game scene, builds a generated season, plays six matchdays so
	## every club has a form, opens the TABLE sheet and presses its `FORM` door,
	## then shoots the desktop sheet and the phone-landscape pose. Prints the column
	## geometry, the pip lane and the scroll the reading needs beside the pixels.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=league_form_shots


	const SEED := 1112


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Form Reading Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("SKIP no season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 6 and guard < 16:
			season.advance()
			guard += 1
		league.show_season(season)
		await _frames(3)
		league.screen.click("table")
		await _frames(2)
		league.screen.click("tbl:mode:form")
		await _frames(3)
		_report("desktop_1280", league)
		await _shot("league_form_1600", 4)
		await _width(league, 730.7)
		_report("compact_730", league)
		await _shot("league_form_730", 4)
		await _width(league, 411.0)
		_report("phone_411", league)
		league.close()
		await _frames(2)
		print("EXIT")
		quit()

	func _width(league: LeagueHost, design_width: float) -> void:
		var scale := maxf(league.screen.size.x / design_width, 1.0)
		scene.hud_scale = scale
		league.sync(Transform2D.IDENTITY.scaled(Vector2(scale, scale)), scale, false)
		league.screen.refresh()
		await _frames(3)

	func _report(name: String, league: LeagueHost) -> void:
		var screen: LeagueScreen = league.screen
		var vp: Vector2 = screen.design_vp()
		var heads: Array = []
		var lanes: Array = []
		var rows := 0
		var names: Array = []
		for item in screen.buttons:
			var kind := str(item.get("kind", ""))
			if kind == "head":
				heads.append("%s@%.0f" % [str(item["label"]), (item["rect"] as Rect2).position.x])
			elif kind == "table_row":
				rows += 1
				if lanes.is_empty():
					var places: Dictionary = item["places"]
					for col in places["cols"]:
						lanes.append("%s=%s" % [str(col["label"]), Rect2(float(col["right"]) - float(col["w"]), 0.0, float(col["w"]), 0.0)])
				if names.size() < 3:
					names.append("%s %s" % [str((item["row"] as Dictionary).get("club_abbr", "")),
						LeagueFormGuide.label(item.get("form", []))])
		print("FORM %s vp=%s mode=%s rows=%d heads=%s lanes=%s hscroll=%.0f of %.0f" % [
			name, str(vp), screen.sheets.book.table.mode, rows, str(heads), str(lanes),
			screen.body.hscroll, screen.body.max_hscroll()])
		print("FORM marks ", str(names))

class league_interest_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for Teams of Interest (#104).
	##
	## Boots the real game scene, builds a generated season, follows one club, and
	## writes the poses the feature shows: the hub with the followed club's names
	## gold and its game marked FOLLOWED, the full table with the same mark, and the
	## club's team page carrying its FOLLOWING door. Run it on a display — a headless
	## run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_interest_shots


	const SEED := 2030
	const CLUB := "ENG-MUN1"


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Interest Season", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		# Two rounds so the table and the day carry played rows beside the plan.
		season.advance()
		season.advance()
		league.show_season(season)
		# Follow the club, then make sure the day it plays is the day on screen.
		season.set_interest(CLUB, true)
		season.save.set_date(season.record.fixtures.all(3)[0]["kickoff"])
		season.save.set_matchday(3)
		league.screen.refresh()
		await _shot("interest_hub", 4)
		league.screen.click("table")
		await _shot("interest_table", 4)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		league.screen.click("club:" + CLUB)
		await _frames(4)
		await _shot("interest_team_page", 4)
		print("EXIT season=", season.save.slug, " interests=", season.record.interest.interests())
		quit()

class league_panel_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for Teams of Interest, the left panel and System (#103).
	##
	## Boots the real game scene, builds a generated season with eight rounds played,
	## then walks the panel, the interest list and its search, a long-press context
	## menu, Stats and System, writing a PNG per pose into `res://shots/`. Run on a
	## display — a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --resolution 1600x900 \
	##     --script res://tools/shots/run.gd -- --theme=league_panel_shots


	const SEED := 2033


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Panel Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("league_panel_closed", 4)
		# Mid-slide and settled: the panel's own clock, not a jump cut (#110).
		league.screen.panel.open()
		_hold_mid_slide(league.screen)
		# The panel clock only paints through the overlay's redraw, so ask for one
		# and let the shot read the real frame (#103).
		league.screen.overlay.queue_redraw()
		await _shot("league_panel_sliding", 4)
		league.screen.panel.open()
		league.screen.panel.settle()
		league.screen.refresh()
		await _shot("league_panel", 4)
		league.screen.click("nav:interest")
		league.screen.panel.settle()
		await _shot("league_interest", 4)
		for code in [KEY_A, KEY_R, KEY_S]:
			league.screen.key(code)
		await _shot("league_interest_search", 4)
		league.screen.click("interest:add:ARS")
		league.screen.click("interest:add:LIV")
		await _shot("league_interest_marked", 4)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		league.screen.panel.settle()
		# A hold on a club name: the shortlist's own door, over the hub (#107).
		var zone := _name(league.screen)
		if not zone.is_empty():
			var at: Vector2 = (zone["rect"] as Rect2).get_center()
			league.screen.interest.press_at(at)
			league.screen.interest.tick(InterestPress.HOLD + 0.01)
			league.screen.refresh()
			await _shot("league_interest_menu", 4)
			league.screen.interest.close()
			league.screen.refresh()
		var plan: Array = season.plan()
		var home := str(plan[0]["home_club_id"])
		season.record.interest.set_interest(home, true)
		league.screen.refresh()
		await _shot("league_hub_marked", 4)
		league.screen.click("nav:stats")
		league.screen.panel.settle()
		await _shot("league_stats", 4)
		league.screen.click("nav:system")
		league.screen.panel.settle()
		await _shot("league_system", 4)
		league.screen.click("sys:save")
		await _shot("league_save", 4)
		# A finished season's Stats carries the Podium door (#108).
		league.screen.click("sys:cancel")
		season.save.set_status("complete")
		season.save.reload()
		league.screen.panel.open()
		league.screen.panel.settle()
		league.screen.click("nav:stats")
		league.screen.panel.settle()
		league.screen.refresh()
		await _shot("league_stats_podium", 4)
		print("EXIT interest=", season.record.interest.interests(), " slug=", season.save.slug)
		quit()

	## Advance the panel's own clock part of the way out and freeze it there, so a
	## screenshot catches a frame the slide really painted. A settled (0 or 1) value
	## would silently become a closed or open shot again.
	func _hold_mid_slide(screen: LeagueScreen) -> void:
		screen.panel.update(LeaguePanel.SLIDE * 0.64)
		screen.panel.target = screen.panel.slide
		if screen.panel.slide <= 0.05 or screen.panel.slide >= 0.95:
			print("WARN mid-slide hold landed at ", screen.panel.slide)
		print("SLIDE held at ", screen.panel.slide)

	## The first club name the hub painted, in design space.
	func _name(screen: LeagueScreen) -> Dictionary:
		if screen.rows_names == null:
			return {}
		for zone in screen.rows_names.zones:
			return zone
		return {}

class league_penalty_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #171: an AUTO report can show a penalty goal.
	##
	## Boots the real game scene, builds a generated season, settles matchdays until
	## one played report carries a tagged penalty, then shoots:
	##
	##   * the match report on a desktop window,
	##   * the day's results / roundup rows,
	##   * the same report and roundup at the phone design space,
	##   * the generated AUTO clip of that penalty, mid spot kick.
	##
	## Writes a PNG per pose into `res://shots/`. Run it on a display; a headless run
	## has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_penalty_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Penalty Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		var reports: Array = []
		var pen_fx := ""
		var pen_index := -1
		var pen_minute := 0
		var pen_name := ""
		var guard := 0
		while pen_fx == "" and guard < 8:
			var result := season.advance()
			reports = result.get("played", [])
			for report in reports:
				for row in report.get("highlights", []):
					if int(row.get("penalty", 0)) == 1:
						pen_fx = str(report["fixture"]["id"])
						pen_index = int(row["goal_index"])
						pen_minute = int(row["minute"])
						pen_name = str(row["scorer_name"])
						break
				if pen_fx != "":
					break
			guard += 1
		if pen_fx == "":
			print("EXIT no penalty in the first %d matchdays" % guard)
			quit()
			return
		for e in season.report(pen_fx)["events"]:
			if str(e["kind"]) == "goal":
				print("GOAL %s' %s penalty=%s" % [e["minute"], e.get("player_name", ""), e.get("penalty", 0)])
		print("PENALTY fixture=%s goal_index=%d minute=%d scorer=%s" % [pen_fx, pen_index, pen_minute, pen_name])
		league.screen.pages.show_report(pen_fx)
		await _shot("issue-171-report-desktop", 4)
		league.screen.pages.show_roundup(reports)
		await _shot("issue-171-roundup-desktop", 4)
		# Phone design space: scale the league layer so the compact sheet is chosen.
		await _width(league, 913.0)
		league.screen.pages.show_report(pen_fx)
		await _shot("issue-171-report-phone", 4)
		league.screen.pages.show_roundup(reports)
		await _shot("issue-171-roundup-phone", 4)
		# Play the generated clip of that penalty. The strike lands early in the
		# vignette, so the shots bracket the spot kick.
		await _width(league, 1280.0)
		league.screen.pages.show_report(pen_fx)
		league.screen.click("goal:%d" % pen_index)
		await _frames(45)
		_report_replay("setup")
		await _shot("issue-171-clip-setup", 4)
		await _frames(150)
		_report_replay("strike")
		await _shot("issue-171-clip-strike", 4)
		await _frames(70)
		_report_replay("net")
		await _shot("issue-171-clip-net", 4)
		await _frames(40)
		_report_replay("goal")
		await _shot("issue-171-clip-goal", 4)
		print("EXIT ok fixture=", pen_fx, " index=", pen_index)
		quit()

	func _width(league: LeagueHost, design_width: float) -> void:
		var scale := maxf(league.screen.size.x / design_width, 1.0)
		scene.hud_scale = scale
		league.sync(Transform2D.IDENTITY.scaled(Vector2(scale, scale)), scale, false)
		league.screen.refresh()
		await _frames(3)
		print("DESIGN VP ", league.screen.design_vp(), " window ", league.screen.size, " scale ", scale)

	func _report_replay(label: String) -> void:
		var rp = scene.replay
		print("REPLAY %s active=%s paused=%s menus=%s speed=%.2f t=%.2f len=%.2f" % [label,
			str(rp != null), str(scene.paused), str(scene.menus.active()), float(scene.speed),
			float(rp.t) if rp != null else -1.0, float(rp.length) if rp != null else -1.0])

class league_scroll_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the league scroll fix (issue #69).
	##
	## Boots the real game scene in the handheld design space (`--ui-scale=2.2`),
	## builds a generated season, then shoots the table and the hub at the top of
	## their scroll and again after a finger drag. Run it on a display (or under
	## `xvfb-run`); a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_scroll_shots --ui-scale=2.2


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Scroll Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		print("VP ", league.screen.design_vp(), " SCALE ", league.screen.ui_scale)
		await _shot("issue69_hub_top")
		_drag(league, Vector2(400.0, 330.0), Vector2(400.0, 130.0))
		await _shot("issue69_hub_scrolled")
		print("HUB scroll ", league.screen.body.scroll, " of ", league.screen.body.max_scroll())
		league.screen.click("table")
		await _shot("issue69_table_top")
		print("TABLE scroll ", league.screen.body.scroll, " of ", league.screen.body.max_scroll())
		_drag(league, Vector2(400.0, 330.0), Vector2(400.0, 120.0))
		await _shot("issue69_table_scrolled")
		print("TABLE scroll ", league.screen.body.scroll, " of ", league.screen.body.max_scroll())
		league.screen.key(KEY_END)
		await _shot("issue69_table_end")
		print("TABLE end ", league.screen.body.scroll, " of ", league.screen.body.max_scroll())
		print("EXIT season=", season.save.slug)
		quit()

	## A finger drag through the same handler the game uses.
	func _drag(league: LeagueHost, from: Vector2, to: Vector2, steps: int = 6) -> void:
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		league.handle_input(down, from)
		var p := from
		for i in range(1, steps + 1):
			p = from.lerp(to, float(i) / float(steps))
			var motion := InputEventMouseMotion.new()
			motion.position = p
			league.handle_input(motion, p)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		league.handle_input(up, p)

class league_system_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the System sheet (#109).
	##
	## Boots the real game scene, builds a generated season and plays three rounds so
	## the date and table have a shape, then shoots:
	##
	##   * the hub with its `SYSTEM` door,
	##   * the System sheet itself,
	##   * Save As with its name field open,
	##   * the load list opened from inside the season.
	##
	## Writes a PNG per pose into `res://shots/` and prints what it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_system_shots


	func _initialize() -> void:
		boot()
		root.size = Vector2i(1600, 900)
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("System Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 3 and guard < 10:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("issue109_hub_system_door", 4)
		league.screen.click("system")
		await _shot("issue109_system", 4)
		_print_doors(league, "system")
		league.screen.click("sys:save")
		await _shot("issue109_save_as", 4)
		print("SAVE AS name=", league.screen.state.sys["name"])
		league.screen.click("sys:cancel")
		await _frames(2)
		_scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _frames(3)
		await _shot("issue109_system_phone", 4)
		league.screen.click("sys:save")
		await _shot("issue109_save_as_phone", 4)
		league.screen.click("sys:cancel")
		_scale(0.0)
		await _frames(3)
		league.screen.click("sys:quick")
		await _shot("issue109_quick_saved", 4)
		print("QUICK status=", league.screen.state.sys["status"])
		league.screen.click("sys:load")
		await _shot("issue109_load_from_season", 4)
		print("LOAD mode=", league.screen.mode, " saves=", league.screen.state.saves.size())
		print("EXIT season=", season.save.slug)
		quit()

	func _print_doors(league: LeagueHost, label: String) -> void:
		var ids: Array = []
		for item in league.screen.buttons:
			if str(item["id"]) != "":
				ids.append(str(item["id"]))
		print(label, " doors=", ", ".join(PackedStringArray(ids)))

	func _scale(ui_scale: float) -> void:
		scene.dev.ui_scale = ui_scale
		scene._sync_overlay_scale()
		if scene.menus.league.screen.is_open():
			scene.menus.league.screen.refresh()

class league_touch_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the league's touch targets (#204).
	##
	## Boots the real game scene, builds a generated season, then presents the table
	## as a handset would see it — the touch pose on and a 913x411 design space — and
	## shoots:
	##
	##   * the compact table with finger-sized rows and sortable headers,
	##   * the same table after a header press, so the sorted rule is visible in a
	##     48-unit band,
	##   * the closed drawer door, which is now a labelled square inboard of the
	##     gesture strip,
	##   * the panel that door opens.
	##
	## With `--touch=0` it shoots the desktop reading instead: the same season, no
	## touch pose, so the frame shows the dense pitch the desktop keeps.
	##
	## It also prints the geometry it shot, so the numbers are checkable without the
	## pictures. Run it on a display; a headless run has no frame to read back.
	##
	## The window is sized to the design space times the scale, with the stretch mode
	## switched off, **before** the scene boots: a plain `--resolution` is mapped onto
	## the project's base viewport, so a "phone" capture came out at 999.5x450 design
	## units instead of the handset's 913x411. The chrome layer is then set to that
	## same factor, so one design unit is exactly `scale` device pixels — without it
	## the window says 913x411 while the shell keeps drawing at its own 1.25 density.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_touch_shots -- \
	##     --design=913x411 --scale=2 --touch=1
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_touch_shots -- \
	##     --design=1600x900 --scale=1 --touch=0


	const SEED := 2041

	## The handset the targets are sized for, in design units.
	const DESIGN := Vector2i(913, 411)
	## Device pixels per design unit: 2x keeps the 48-unit rows' type readable.
	const SCALE := 2

	var design: Vector2i = DESIGN
	var scale: int = SCALE
	var touch := true

	func _initialize() -> void:
		_parse_args()
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Touch Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 6 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		_pose(league)
		league.screen.click("nav:table")
		league.screen.refresh()
		await _frames(2)
		_report(league.screen, "table")
		await _shot("league_touch_table" if touch else "league_table_desktop")
		if not touch:
			print("EXIT ok")
			quit()
			return

		league.screen.click("tbl:mode:full")
		league.screen.refresh()
		await _frames(2)
		await _shot("league_touch_table_full", 2)

		league.screen.click("tbl:sort:points")
		league.screen.refresh()
		await _frames(2)
		await _shot("league_touch_table_sorted", 2)

		league.screen.panel.close()
		league.screen.panel.settle()
		league.screen.refresh()
		await _frames(2)
		await _shot("league_touch_drawer", 2)

		league.screen.click("panel")
		league.screen.panel.settle()
		league.screen.refresh()
		await _frames(2)
		await _shot("league_touch_panel", 2)
		print("EXIT ok")
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr("--design=".length()).split("x")
				if parts.size() == 2:
					design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr("--scale=".length())), 1)
			elif raw.begins_with("--touch="):
				touch = int(raw.substr("--touch=".length())) != 0

	## One coherent reading: the chrome layer, the sheet and the window all carry the
	## same factor, so one design unit is exactly `scale` device pixels. The shell
	## computes its own density from the display, which would leave a "913x411 at 2x"
	## frame drawn at 1.25 pixels per unit — the pose would name one space and the
	## picture another.
	func _pose(league: LeagueHost) -> void:
		var factor := float(scale)
		scene.chrome_scale = factor
		league.layer.transform = Transform2D.IDENTITY.scaled(Vector2(factor, factor))
		league.screen.ui_scale = factor
		league.screen.touch = touch
		league.screen.refresh()

	## Print what the pose actually laid, so the shot and the numbers agree.
	func _report(screen, pose: String) -> void:
		var vp: Vector2 = screen.design_vp()
		var view: Dictionary = LeagueView.build(screen)
		var items: Array = LeagueTableView.new().layout(vp, view)
		var row_h := 0.0
		var head_h := 0.0
		var rows := 0
		for item in items:
			var rect: Rect2 = item["rect"]
			if str(item["kind"]) == "table_row":
				rows += 1
				row_h = maxf(row_h, rect.size.y)
			elif str(item["kind"]) == "head" and str(item["id"]) != "":
				head_h = maxf(head_h, rect.size.y)
		print("SHOT %s vp=%s touch=%s rows=%d row_h=%.1f head_h=%.1f door=%s" % [
			pose, vp, str(screen.touch), rows, row_h, head_h, str(screen.panel.tab_rect(vp))])

class league_watch_shots extends "res://tools/shots/scenario.gd":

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
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=league_watch_shots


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

class league_watch_doors_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #418: a watched league fixture offers no Change
	## teams and no Restart on any entry point, while a single match keeps both.
	##
	## Boots the real game scene and reads one match twice. First a single match from
	## the picker: the strip's `RESTART` answers, the fixture card's `CHANGE TEAMS`
	## answers, `R` reseeds and `T` opens the picker. Then a generated season with one
	## fixture marked to watch: the same two doors are painted dead on the desktop and
	## in a handset space (where the strip grows a `TEAMS` door), `R` and `T` change
	## nothing, and `MENU` still hands the season the match, which finishes at speed
	## and is saved. Writes a PNG per pose into `res://shots/` and prints every
	## reading, so the pictures and the numbers can be checked together. Run it on a
	## display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_watch_doors_shots

	## The fixture card's CHANGE TEAMS rect as `HudTopBand.meta` lays it: the panel
	## sits at (24, 24) and the door 12 units in and 68 down, 262 x 20 units.

	const CARD_DOOR := Rect2(36.0, 92.0, 262.0, 20.0)


	const DESKTOP := Vector2i(1600, 900)

	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-LIV1")
		_kick_briefing()
		await _frames(2)
		scene.paused = true
		scene.hud.queue_redraw()
		await _frames(2)
		print("SINGLE viewer=", scene.home_id, " v ", scene.away_id, " friendly=", scene.billing.friendly)
		await _probe("single match")
		await _shot("issue-418-single-match-desktop", 4)
		scene.paused = true
		scene.hud.set_hud_visible(false, true)
		scene.hud.queue_redraw()
		await _frames(3)
		await _shot("issue-418-match-hud-hidden", 4)
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _frames(3)

		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Doors Evidence", "generated", "fixture_days", 418)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		var held := str(league.screen.current_view()["plan"][0]["id"])
		league.screen.click("toggle:" + held)
		league.screen.click("continue")
		_kick_briefing()
		await _frames(2)
		scene.paused = true
		scene.hud.queue_redraw()
		await _frames(2)
		print("WATCH fixture=", held, " viewer=", scene.home_id, " v ", scene.away_id,
			" watching=", season.watching_fixture, " friendly=", scene.billing.friendly)
		await _probe("league watch")
		await _shot("issue-418-league-watch-desktop", 4)

		scene.dev.ui_scale = 2.2
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1826, 822)
		DisplayServer.window_set_size(Vector2i(1826, 822))
		scene._sync_overlay_scale()
		scene.hud.queue_redraw()
		await _frames(3)
		await _probe("league watch (phone)")
		await _shot("issue-418-league-watch-phone", 4)
		scene.dev.ui_scale = 0.0
		scene.touch = false
		root.size = DESKTOP
		DisplayServer.window_set_size(DESKTOP)
		scene._sync_overlay_scale()
		await _frames(3)

		scene.menus.open_menu()
		var guard := 0
		while league.watch.settling() and guard < 40000:
			league.watch.tick()
			guard += 1
		print("LEFT settling=", league.watch.settling(), " slices=", guard,
			" played=", str(season.report(held).get("played", false)),
			" shell=", str(scene.menus.shell.visible), " season_open=", str(league.is_open()))
		print("EXIT ok fixture=", held)
		quit()

	## Read what the two doors do, then put the scene back the way it was so the
	## picture matches the numbers.
	func _probe(label: String) -> void:
		await _frames(1)
		scene.hud.queue_redraw()
		await _frames(1)
		var ids: Array = []
		for b in scene.hud.buttons:
			ids.append(str(b["id"]))
		var card_drawn: bool = not scene.hud.touch and not HudLayout.is_compact(scene.hud.design_vp())
		var card_answers: String = scene.hud.button_at(CARD_DOOR.get_center()) if card_drawn else ""
		var seed_before: int = scene.seeded
		var clock_before: float = scene.engine.clock
		var phase_before: String = str(scene.engine.phase)
		_key(KEY_R)
		var reseeded: bool = scene.seeded != seed_before or scene.engine.clock < clock_before
		_key(KEY_T)
		var picker: bool = scene.select_open
		print("%s: doors=%s card=T@%s card_answers=%s R_reseeded=%s T_picker=%s" % [
			label, str(ids), str(CARD_DOOR),
			card_answers if card_answers != "" else ("not on this pose" if not card_drawn else "none"),
			str(reseeded), str(picker)])
		if picker:
			_key(KEY_ESCAPE)
		if reseeded:
			scene.engine.phase = phase_before
			scene.hud.queue_redraw()
			await _frames(1)

	## Every watched match opens the pre-match briefing first (#157): kick it off so
	## the pose this tool reads is the match, not the briefing.
	func _kick_briefing() -> void:
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")

	func _key(code: int) -> void:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = true
		scene._input(ev)

class league_busy_work_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the chunked create/Continue work (#875): the busy door
	## with its live step count while the job is still stepping across frames.
	## Writes a PNG per pose into `res://shots/`.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=league_busy_work_shots


	const SEED := 8731


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Busy Work Evidence", "generated", "fixture_days", SEED,
			["PL", "LL", "BL"])
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		await _frames(3)
		await _shot("league_work_hub_idle")
		league.screen.season.record.fixtures.set_watch(
			str((season.record.fixtures.pending_upto(season.save.current_date())[0])["id"]), false)
		league.screen.click("continue")
		await _frames(2)
		print("BUSY continue busy=%s door=%s done=%d/%d" % [league.screen.busy,
			league.screen.busy_door, league.screen.busy_done, league.screen.busy_total])
		await _shot("league_work_busy_continue", 1)
		LeagueBusy.run_to_end(league.screen)
		await _frames(2)
		league.screen.pages.open_wizard()
		league.screen.state.wizard["name"] = "Busy Shot %d" % Time.get_ticks_msec()
		await _frames(2)
		league.screen.click("create")
		await _frames(2)
		print("BUSY create busy=%s door=%s done=%d/%d" % [league.screen.busy,
			league.screen.busy_door, league.screen.busy_done, league.screen.busy_total])
		await _shot("league_work_busy_create", 1)
		LeagueBusy.run_to_end(league.screen)
		await _frames(2)
		league.screen.pages.open_wizard()
		await _frames(2)
		league.screen.click("back")
		await RenderingServer.frame_post_draw
		print("BUSY back busy=%s door=%s mode=%s" % [league.screen.busy,
			league.screen.busy_door, league.screen.mode])
		_save("league_work_busy_back")
		await _frames(3)
		print("BUSY back landed mode=%s busy=%s" % [league.screen.mode, league.screen.busy])
		print("EXIT mode=%s busy=%s" % [league.screen.mode, league.screen.busy])
		quit()

class advance_stop_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for ADVANCE TO DATE live progress and stop (#1217): the
	## live STOP door and caption while the run works, the dimmed STOPPING door,
	## and the STOPPED AT landing. Writes a PNG per pose into `res://shots/`.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=advance_stop_shots


	const SEED := 1217


	func _initialize() -> void:
		boot()
		await _frames(4)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Advance Stop Evidence", "generated", "", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		await _frames(3)
		var screen = league.screen
		var current := str(season.save.current_date())
		var target := FixtureCalendar.add_days(current, 40)
		screen.mode = LeagueScreen.MODE_CALENDAR
		screen.state.month = target.substr(0, 7)
		LeagueCalendar.open(screen)
		screen.state.day = target
		screen.refresh()
		await _shot("advance_1217_calendar_ready")
		screen.click(LeagueBusy.ADVANCE)
		await _frames(2)
		LeagueBusy.tick(screen, 0.0)
		screen.refresh()
		await _shot("advance_1217_running", 1)
		print("ADV running busy=%s label=%s caption=%s" % [screen.busy,
			_item(screen, LeagueBusy.ADVANCE), _caption(screen)])
		screen.click(LeagueBusy.ADVANCE)
		await _frames(1)
		screen.refresh()
		print("ADV stopping busy_stop=%s label=%s" % [screen.busy_stop,
			_item(screen, LeagueBusy.ADVANCE)])
		await _shot("advance_1217_stopping", 0)
		LeagueBusy.run_to_end(screen)
		await _frames(3)
		print("ADV landed date=%s notice=%s mode=%s" % [season.save.current_date(),
			screen.state.advance_notice, screen.mode])
		await _shot("advance_1217_stopped")
		await _phone(league)
		quit()

	func _phone(league: LeagueHost) -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(913, 411) * 2
		DisplayServer.window_set_size(Vector2i(913, 411) * 2)
		await _frames(3)
		league.screen.touch = true
		league.screen.ui_scale = 2.0
		var season = league.screen.season
		var current := str(season.save.current_date())
		var target := FixtureCalendar.add_days(current, 30)
		var screen = league.screen
		screen.mode = LeagueScreen.MODE_CALENDAR
		screen.state.month = target.substr(0, 7)
		LeagueCalendar.open(screen)
		screen.state.day = target
		screen.refresh()
		screen.click(LeagueBusy.ADVANCE)
		await _frames(2)
		LeagueBusy.tick(screen, 0.0)
		screen.refresh()
		await _shot("advance_1217_phone_running", 1)
		print("ADV phone running busy=%s label=%s caption=%s" % [screen.busy,
			_item(screen, LeagueBusy.ADVANCE), _caption(screen)])

	func _item(screen, id: String) -> String:
		for item in screen.buttons:
			if str(item.get("id", "")) == id:
				return str(item.get("label", ""))
		return ""

	func _caption(screen) -> String:
		var adv: Dictionary = screen.current_view().get("advance", {})
		return "%s · %d LEFT" % [str(adv.get("current", "")), int(adv.get("remaining", 0))]

class europe_hub_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the Europe hub as a Control tree (#514).
	##
	## Boots the real game scene, builds a generated season with the UEFA
	## competitions on, plays the qualifying rounds so the hub carries cards, a
	## pending draw and a UEFA night, opens the hub and shoots the desktop and
	## handset readings.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=europe_hub_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=europe_hub_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 5142


	var design: Vector2i = Vector2i(1600, 900)
	var scale: int = 1
	var touch := false

	func _initialize() -> void:
		_parse_args()
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		scene.menus.close()
		var season := LeagueSeason.create("Europe Evidence", "generated", "fixture_days", SEED,
			["PL"], false, [], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var league: LeagueHost = scene.menus.league
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		screen.touch = touch
		screen.ui_scale = float(scale)
		LeagueEuropeActions.open(screen)
		screen.refresh()
		await _frames(3)
		print("MODE ", screen.mode)
		_report(screen)
		await _shot("issue514_europe_hub_%s" % _tag())
		print("EXIT ok")
		quit()

	func _tag() -> String:
		return "phone" if touch else "desktop"

	func _report(screen) -> void:
		var ids: Array = []
		for item in screen.buttons:
			if str(item.get("id", "")) != "":
				ids.append(str(item["id"]))
		print("DOORS ", ", ".join(PackedStringArray(ids)))
		var body = screen.sheets.europe.europe_layer()
		print("BODY cards=", body._cards.size(), " captions=", body._captions.size(),
			" chips=", body._chips.size(), " notes=", body._notes.size(),
			" rows=", body.strip._rows.size())
		print("NAMES zones=", screen.rows_names.zones.size() if screen.rows_names != null else -1)

	func _parse_args() -> void:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--design="):
				var parts: PackedStringArray = arg.trim_prefix("--design=").split("x")
				if parts.size() == 2:
					design = Vector2i(int(parts[0]), int(parts[1]))
			elif arg.begins_with("--scale="):
				scale = int(arg.trim_prefix("--scale="))
			elif arg.begins_with("--touch="):
				touch = arg.trim_prefix("--touch=") == "1"

class europe_shots extends "res://tools/shots/scenario.gd":


	const SEED := 4370437


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		var season := LeagueSeason.create("Europe Evidence", "generated", "fixture_days", SEED,
			["PL"], false, [], true)
		if season == null:
			print("EXIT no season")
			quit()
			return
		_run_to(season, "UCL", "POLP")
		var league: LeagueHost = scene.menus.league
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		LeagueEuropeActions.open(screen)
		await _shot("issue437_europe_hub", 6)
		LeagueEuropeActions.open_draw(screen, "UCL", "LP")
		screen.state.europe_draw["revealed"] = 12
		screen.refresh()
		await _shot("issue437_draw", 6)
		LeagueDoors.go(screen, LeagueScreen.MODE_EUROPE_STAGE)
		screen.state.europe = {"comp": "UCL", "tab": "table", "round": ""}
		screen.refresh()
		await _shot("issue437_league_phase", 6)
		screen.state.europe["tab"] = "qualifying"
		screen.refresh()
		await _shot("issue437_qualifying", 6)
		_settle(season, "UCL", "LP")
		LeagueEuropeDraws.mark_seen(season.save, "UCL", "KOPO")
		screen.state.europe["tab"] = "bracket"
		screen.state.europe["round"] = "KOPO"
		screen.refresh()
		await _shot("issue437_bracket", 6)
		screen.mode = LeagueScreen.MODE_CALENDAR
		screen.state.calendar_filter = ""
		screen.state.month = "2026-07"
		LeagueCalendar.open(screen)
		await _shot("issue437_calendar", 6)
		_phone()
		await _frames(4)
		screen.touch = true
		screen.mode = LeagueScreen.MODE_EUROPE
		screen.refresh()
		await _shot("issue437_hub_phone", 6)
		screen.mode = LeagueScreen.MODE_EUROPE_STAGE
		screen.state.europe = {"comp": "UCL", "tab": "table", "round": ""}
		screen.refresh()
		await _shot("issue437_table_phone", 6)
		scene.get_window().size = Vector2i(1600, 900)
		await _frames(6)
		screen.touch = false
		_finish(season)
		league.show_season(season, true)
		await _shot("issue437_podium", 6)
		print("DONE")
		quit()

	func _settle(season: LeagueSeason, competition_id: String, round_id: String) -> void:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
		if round_id == LeagueUefa.LEAGUE_STAGE:
			season.record.standings.recompute()
		else:
			PLDatabase.execute(
				"UPDATE cup_tie SET home_goals = 4, away_goals = 2, winner_club_id = home_club_id "
				+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
			if LeagueEurope.KO_ROUNDS.has(round_id):
				LeagueUefaKnockout.after_round(season, competition_id, round_id)
		LeagueUefaState.advance(season, competition_id, round_id)

	func _run_to(season: LeagueSeason, competition_id: String, last: String) -> void:
		for rid in LeagueUefa.round_ids(competition_id):
			var round_id := str(rid)
			if not LeagueUefa.has_stage(competition_id, round_id):
				continue
			_settle(season, competition_id, round_id)
			if round_id == last:
				return

	func _finish(season: LeagueSeason) -> void:
		for cid in LeagueUefa.IDS:
			_run_to(season, str(cid), "F")
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = 'PL';")
		season.record.standings.recompute()
		season.save.set_status("complete")

	func _phone() -> void:
		scene.touch = true
		scene.get_window().size = Vector2i(913, 411)

class uefa_season_shots extends "res://tools/shots/scenario.gd":


	const SEED := 4810042


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		var season := LeagueSeason.create("UEFA Season Two Evidence", "generated", "fixture_days", SEED,
			["PL"], true, [], true)
		if season == null:
			print("EXIT no season")
			quit()
			return
		_finish(season)
		var places := _places(season)
		_pin_cup_final("FAC", str(places[11]), str(places[13]))
		_pin_cup_final("EFLC", str(places[1]), str(places[14]))
		var result := SeasonRollover.apply(season)
		print("ROLLOVER %s carried %s" % [str(result.get("ok", false)),
			",".join(PackedStringArray(_strings(result.get("carried", []))))])
		if not bool(result.get("ok", false)):
			quit()
			return
		var league: LeagueHost = scene.menus.league
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		LeagueEuropeActions.open(screen)
		await _shot("issue481_europe_hub", 6)
		screen.state.europe = {"comp": "UCL", "tab": "entrants", "round": ""}
		LeagueDoors.go(screen, LeagueScreen.MODE_EUROPE_STAGE)
		screen.refresh()
		await _shot("issue481_entrants", 6)
		_phone()
		await _frames(6)
		league.show_season(season)
		screen = league.screen
		screen.touch = true
		LeagueEuropeActions.open(screen)
		await _shot("issue481_hub_phone", 6)
		LeagueDoors.go(screen, LeagueScreen.MODE_EUROPE_STAGE)
		screen.state.europe = {"comp": "UEL", "tab": "entrants", "round": ""}
		screen.refresh()
		await _shot("issue481_entrants_phone", 6)
		scene.get_window().size = Vector2i(1600, 900)
		await _frames(6)
		scene.touch = false
		print("DONE")
		quit()

	func _strings(values: Array) -> Array:
		var out: Array = []
		for value in values:
			out.append(str(value))
		return out

	func _places(season: LeagueSeason) -> Array:
		var out: Array = []
		for row in season.record.standings.table("PL"):
			out.append(str(row["club_id"]))
		return out

	func _pin_cup_final(competition_id: String, winner: String, loser: String) -> void:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
			+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES (?, 'F', 0, ?, ?, ?, 2, 0);",
			[competition_id, winner, loser, winner])

	func _settle(season: LeagueSeason, competition_id: String, round_id: String) -> void:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
		if round_id == LeagueUefa.LEAGUE_STAGE:
			season.record.standings.recompute()
		else:
			PLDatabase.execute(
				"UPDATE cup_tie SET home_goals = 4, away_goals = 2, winner_club_id = home_club_id "
				+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
			if LeagueEurope.KO_ROUNDS.has(round_id):
				LeagueUefaKnockout.after_round(season, competition_id, round_id)
		LeagueUefaState.advance(season, competition_id, round_id)

	func _run_to(season: LeagueSeason, competition_id: String, last: String) -> void:
		for rid in LeagueUefa.round_ids(competition_id):
			var round_id := str(rid)
			if not LeagueUefa.has_stage(competition_id, round_id):
				continue
			_settle(season, competition_id, round_id)
			if round_id == last:
				return

	func _finish(season: LeagueSeason) -> void:
		for cid in LeagueUefa.IDS:
			_run_to(season, str(cid), "F")
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1;")
		season.record.standings.recompute()
		season.save.set_status("complete")

	func _phone() -> void:
		scene.touch = true
		scene.get_window().size = Vector2i(913, 411)

class cup_field_shots extends "res://tools/shots/scenario.gd":


	const SEED := 5063


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Cup Field Evidence", "generated", "fixture_days", SEED,
			["PL"], true, ["England"])
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_finish(season)
		var champion := _placed(1)
		var winner := _placed(6)
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
			+ "away_club_id, winner_club_id, home_goals, away_goals) "
			+ "VALUES ('FAC', 'F', 0, ?, ?, ?, 3, 1);", [winner, _placed(7), winner])
		print("ROLLOVER champion ", champion, " cup winner ", winner)
		var rolled := SeasonRollover.apply(season)
		print("ROLLOVER ok ", rolled.get("ok", false))
		print("SHIELD field ", str(LeagueCup.entrants("CS", "F")))
		print("SHIELD line ", LeagueCupPools.field_line(season.save, "CS"))
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		screen.click("nav:cups")
		await _frames(3)
		screen.panel.close()
		await _shot_pose("cup_field_cups", _plain.bind(screen), 5)
		screen.click("cup:CS")
		await _shot_pose("cup_field_shield", _plain.bind(screen), 5)
		_phone()
		await _frames(10)
		league.show_season(season)
		screen = league.screen
		screen.touch = true
		await _frames(6)
		screen.click("nav:cups")
		await _frames(3)
		screen.panel.close()
		await _frames(2)
		screen.click("cup:CS")
		await _shot_pose("cup_field_shield_phone", _plain.bind(screen), 5)
		print("EXIT shots done")
		quit()

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture;"):
			var home := str(row["home_club_id"])
			var away := str(row["away_club_id"])
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3, str(row["id"])])
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()
		SeasonSettle.apply(season)

	func _placed(place: int) -> String:
		var season: LeagueSeason = LeagueSeason.active
		for row in season.record.standings.table("PL"):
			if int(row.get("position", 0)) == place:
				return str(row.get("club_id", ""))
		return ""

	func _phone() -> void:
		scene.touch = true
		scene.get_window().size = Vector2i(913, 411)

	func _plain(_screen: LeagueScreen) -> void:
		pass

class cup_hub_shots extends "res://tools/shots/scenario.gd":


	const SEED := 4591


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Cup Evidence", "generated", "fixture_days", SEED, ["PL"],
			true, ["England"])
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _shot_pose("cup_wizard", _wizard_pose.bind(league), 5)
		league.show_season(season)
		screen.click("panel")
		screen.panel.settle()
		await _shot_pose("cup_panel", _plain.bind(screen), 5)
		screen.click("nav:cups")
		await _shot_pose("cup_hub", _plain.bind(screen), 5)
		screen.click("cup:FAC")
		await _shot_pose("cup_rounds", _plain.bind(screen), 5)
		screen.click("cupbracket:FAC:R1")
		await _shot_pose("cup_bracket", _plain.bind(screen), 5)
		screen.click("cupround:FAC:QF")
		await _shot_pose("cup_bracket_qf", _plain.bind(screen), 5)
		screen.click("back")
		LeagueBusy.tick(screen)
		screen.click("cupdraw:FAC:R1")
		await _frames(30)
		await _shot_pose("cup_draw", _plain.bind(screen), 5)
		screen.click("skiptodraw")
		await _shot_pose("cup_draw_settled", _plain.bind(screen), 5)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _shot_pose("cup_revealed", _plain.bind(screen), 5)
		_play_round(screen, "FAC", "R1")
		screen.pages.open_season(season)
		screen.click("panel")
		screen.panel.settle()
		screen.click("nav:cups")
		await _shot_pose("cup_hub_settled", _plain.bind(screen), 5)
		screen.click("calendar")
		await _shot_pose("cup_calendar", _calendar.bind(screen), 5)
		screen.click("back")
		LeagueBusy.tick(screen)
		var guard := 0
		while season.matches_remaining() > 0 and guard < 200:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot_pose("cup_podium", _plain.bind(screen), 5)
		_encyclopedia()
		await _shot_pose("cup_encyclopedia", _enc.bind(), 5)
		print("EXIT done")
		quit()

	func _play_round(screen: LeagueScreen, competition_id: String, round_id: String) -> void:
		for row in PLDatabase.rows(
				"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ?;",
				[competition_id, round_id]):
			LeagueSeasonSim.fixture(LeagueSeason.active, row)
		LeagueSeason.active.record.standings.recompute()
		screen.refresh()

	func _encyclopedia() -> void:
		scene.wiki_host.open_page_over_league(WikiModel.CUP, "FAC")

	func _wizard_pose(league: LeagueHost) -> void:
		scene.menus.open_menu()
		league.open_wizard()

	func _calendar(screen: LeagueScreen) -> void:
		var day := ""
		for date in (screen.state.days_cache as Dictionary).keys():
			var info: Dictionary = screen.state.days_cache[date]
			var by: Dictionary = info.get("by_league", {})
			if by.has("CS") or by.has("EFLC") or by.has("FAC"):
				day = str(date)
				break
		if day != "":
			LeagueCalendar.pick(screen, day)
		screen.refresh()

	func _plain(_screen: LeagueScreen) -> void:
		pass

	func _enc() -> void:
		pass

class knockout_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the watched knockout decider (#702).
	##
	## Boots the real game scene, settles the Community Shield final on kicks, and
	## writes the match report and the cup bracket that read it into `res://shots/`.
	## Run it on a display (or `xvfb-run`); a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=knockout_shots


	func _initialize() -> void:
		boot()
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
		await _shot("knockout_hub", 3)
		league.screen.pages.show_report(str(fx["id"]))
		await _shot("knockout_report_pens", 3)
		print("EXIT pens=", pens, " winner=", str(tie.get("winner", "")))
		quit()

class english_pyramid_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the English pyramid (#258/#259/#260/#261): the New
	## League sheet's country groups on a desktop and on a phone, a Championship
	## table with its own legend, and a five-tier podium carrying the play-offs.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=english_pyramid_shots
	##
	## The season it creates lives in `user://saves` like any other save; the PNGs
	## land in `res://shots/`. It builds the finished season by writing results
	## straight to the ledger (the clock would play 2 588 fixtures) and settles the
	## play-offs through the real summary.

	## The handset the phone shot is taken in: the same 913x411 design space the
	## touch suite uses, at 2 device pixels per unit.

	const PHONE := Vector2i(913, 411)


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _shot("issue261_wizard_desktop")
		_phone_window()
		league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
			scene.chrome_scale, true)
		league.screen.refresh()
		await _shot("issue261_wizard_phone")
		league.close()
		_desktop_window()
		scene._sync_overlay_scale()
		var season := _finished("Pyramid Evidence", 7301,
			["PL", "CH", "L1", "L2", "NL"])
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		league.screen.mode = LeagueScreen.MODE_TABLE
		league.screen.sheets.book.table.league_tab = "CH"
		league.screen.refresh()
		await _shot("issue260_table_championship")
		league.screen.mode = LeagueScreen.MODE_PODIUM
		league.screen.refresh()
		await _shot("issue260_podium")
		var summary := season.summary()
		print("EXIT season=", season.save.slug,
			" brackets=", (summary.get("playoffs", {}) as Dictionary).size(),
			" swaps=", ((summary.get("pyramid", {}) as Dictionary).get("links", []) as Array).size())
		quit()

	func _finished(name: String, seed: int, comps: Array) -> LeagueSeason:
		var built := LeagueSeason.create(name, "generated", "fixture_days", seed, comps)
		if built == null:
			return null
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture;"):
			var home := str(row["home_club_id"])
			var away := str(row["away_club_id"])
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [2 if home < away else 0, 2 if away < home else 0, str(row["id"])])
		built.record.standings.recompute()
		if built.record.fixtures.unplayed() == 0:
			built.save.set_status("complete")
		return built

	## Put the window in the handset's own design space, the way the touch suite
	## does, so the sheet is read at the density a phone actually gets.
	func _phone_window() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = PHONE * 2
		DisplayServer.window_set_size(PHONE * 2)
		scene._sync_overlay_scale()

	## Back to the desktop sheet's own window for the table and the podium.
	func _desktop_window() -> void:
		root.size = Vector2i(1600, 900)
		DisplayServer.window_set_size(Vector2i(1600, 900))

class italian_pyramid_shots extends "res://tools/shots/scenario.gd":


	func _initialize() -> void:
		PLDatabase.cache_dir = "user://shots_italy_cache_%d" % OS.get_process_id()
		LeagueSave.dir = "user://shots_italy_saves_%d" % OS.get_process_id()
		PLDatabase.reset()
		PLRepository.shared().invalidate()
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Italy Evidence", "generated", "fixture_days", 420, ["SA", "SB"])
		if season == null:
			print("EXIT could not create the Italian season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 6 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("issue420_hub", 4)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		league.screen.click("table")
		await _frames(2)
		league.screen.click("tbl:league:SB")
		await _shot("issue420_table_serie_b", 4)
		print("TABLE tab=%s bands=%s labels=%s" % [
			str(league.screen.sheets.book.table.league_tab),
			str(LeagueTableChrome.bands_for(season.save.rules_for("SB"))),
			str(LeagueTableChrome.labels_for(
				LeagueTableChrome.bands_for(season.save.rules_for("SB")), true))])
		scene.menus.close()
		await _frames(2)
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, "SA")
		await _shot("issue420_encyclopedia_serie_a", 4)
		var page := WikiModel.page(WikiModel.LEAGUE, "SA")
		print("ENCYCLOPEDIA title=%s chips=%d" % [str(page.get("title", "")), _chips(page)])
		var serie_a: Array = TeamData.team_ids("SA")
		var club_id := str(serie_a[0]) if not serie_a.is_empty() else ""
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, club_id)
		await _shot("issue420_encyclopedia_club", 4)
		var club := WikiModel.page(WikiModel.TEAM, club_id)
		print("CLUB PAGE title=%s" % str(club.get("title", "")))
		season.close()
		print("EXIT done")
		quit()

	func _chips(page: Dictionary) -> int:
		for block in page.get("blocks", []):
			if str((block as Dictionary).get("k", "")) == "chips":
				return (block["items"] as Array).size()
		return 0

class spanish_pyramid_shots extends "res://tools/shots/scenario.gd":


	func _initialize() -> void:
		PLDatabase.cache_dir = "user://shots_spain_cache_%d" % OS.get_process_id()
		LeagueSave.dir = "user://shots_spain_saves_%d" % OS.get_process_id()
		PLDatabase.reset()
		PLRepository.shared().invalidate()
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(2)
		league.screen.click("wleague:LL2")
		await _shot("issue499_wizard", 4)
		print("WIZARD competitions=%s" % str(league.screen.state.wizard.get("competitions", [])))
		var season := LeagueSeason.create("Spain Evidence", "generated", "fixture_days", 4960, ["LL", "LL2"])
		if season == null:
			print("EXIT could not create the Spanish season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 6 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		await _shot("issue499_hub", 4)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		league.screen.click("table")
		await _frames(2)
		league.screen.click("tbl:league:LL2")
		await _shot("issue499_table_ll2", 4)
		var rules := season.save.rules_for("LL2")
		print("TABLE tab=%s bands=%s labels=%s" % [
			str(league.screen.sheets.book.table.league_tab),
			str(LeagueTableChrome.bands_for(rules)),
			str(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(rules), true))])
		var filial := ""
		for row in season.record.standings.table("LL2"):
			if bool((row as Dictionary).get("filial", false)):
				filial = "%s at %d" % [str((row as Dictionary)["club_name"]),
					int((row as Dictionary)["position"])]
				break
		print("FILIAL %s" % filial)
		scene.menus.close()
		await _frames(2)
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, "LL2")
		await _shot("issue499_encyclopedia", 4)
		var page := WikiModel.page(WikiModel.LEAGUE, "LL2")
		print("ENCYCLOPEDIA title=%s subtitle=%s chips=%d" % [str(page.get("title", "")),
			str(page.get("subtitle", "")), _chips(page)])
		scene.menus.close()
		await _frames(2)
		_finish(season)
		league.show_season(season, true)
		await _shot("issue499_podium", 4)
		var summary := season.summary()
		var sections: Array = summary.get("competitions", [])
		var lower: Dictionary = (sections[1] as Dictionary) if sections.size() > 1 else {}
		print("PODIUM sections=%d lower=%s ladder=%d/%d bracket=%s" % [
			sections.size(), str(lower.get("id", "")),
			((lower.get("promotion", {}) as Dictionary).get("automatic", []) as Array).size(),
			((lower.get("promotion", {}) as Dictionary).get("playoff", []) as Array).size(),
			str(((summary.get("playoffs", {}) as Dictionary).get("LL2", {}) as Dictionary).get("text", ""))])
		season.close()
		print("EXIT done")
		quit()

	func _finish(season: LeagueSeason) -> void:
		var places := {}
		for cid in season.save.actives:
			var table: Array = season.record.standings.table(str(cid))
			for i in range(table.size()):
				places[str((table[i] as Dictionary)["club_id"])] = i
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture;"):
			var home_place: int = places.get(str(row["home_club_id"]), 99)
			var away_place: int = places.get(str(row["away_club_id"]), 99)
			var hg := 2 if home_place < away_place else 0
			var ag := 2 if away_place < home_place else 0
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [hg, ag, str(row["id"])])
		season.record.standings.recompute()
		season.save.set_status("complete")

	func _chips(page: Dictionary) -> int:
		for block in page.get("blocks", []):
			if str((block as Dictionary).get("k", "")) == "chips":
				return (block["items"] as Array).size()
		return 0

class spain_lower_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the Spanish four-tier pyramid (#1227, DR-20261206-02).
	##
	## Boots the real game scene, opens a generated season running the whole Spanish
	## chain, and shoots: the New League floor dropdown (through Segunda Federación),
	## the Primera Federación group table (Group A / Group B), the Segunda Federación
	## table with its filial markers, and the podium. Writes
	## `res://shots/spain_lower_<pose>.png`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=spain_lower_shots


	const SEED := 12270
	const CHAIN := ["LL", "LL2", "LL3", "LL4"]


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Spain Lower Evidence", "generated", "fixture_days", SEED,
			CHAIN)
		if season == null:
			print("SKIP no season")
			quit()
			return
		_play_some(season)
		league.show_season(season)
		await _frames(3)
		await _desktop(league.screen)
		await _phone(league.screen)
		league.close()
		await _frames(2)
		print("EXIT")
		quit()

	func _play_some(season: LeagueSeason) -> void:
		for i in range(6):
			var step: Dictionary = season.advance()
			if bool(step.get("complete", false)):
				break

	func _desktop(screen) -> void:
		await _scale(0.0)
		await _table(screen)
		await _shot("spain_lower_ll3_group_a_1600", 4)
		await _select(screen, "LL3", "B")
		await _shot("spain_lower_ll3_group_b_1600", 4)
		await _select(screen, "LL4", "A")
		await _shot("spain_lower_ll4_group_a_1600", 4)

	func _table(screen) -> void:
		LeagueDoors.open_table(screen)
		await _frames(3)
		_select(screen, "LL3", "A")
		await _frames(3)

	func _select(screen, league: String, group: String) -> void:
		screen.sheets.book.table.league_tab = league
		screen.sheets.book.table.group_tab = group
		screen.refresh()
		await _frames(3)

	func _phone(screen) -> void:
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _table(screen)
		await _shot("spain_lower_ll3_phone", 4)

	func _scale(ui_scale: float) -> void:
		scene.dev.ui_scale = ui_scale
		scene._sync_overlay_scale()
		await _frames(3)
		var screen = scene.menus.league.screen
		if screen != null and screen.is_open():
			screen.refresh()
			await _frames(3)

class formation_surfaces_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #933/#934 follow-up: the preferred-versus-today strip on a
	## wide and a narrow window, the manager page's PREFERRED/TODAY rows, and the
	## club page's PREFERRED row after a matchday pick the side has adapted for.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=formation_surfaces_shots


	const SEED := 20261203
	const OUT := "res://shots"
	const COMP := "CH"
	const CLUB := "ENG-BRC1"


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1600, 900)
		boot()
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
		await _shot_to("formations_club_page", OUT, 6)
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
		await _shot_to("formations_manager_page", OUT, 6)
		scene.wiki_host.close()
		await _frames(2)

	func _kv(page: Dictionary) -> Array:
		var out: Array = []
		for block in page.get("blocks", []):
			if str(block.get("k", "")) == "kv":
				out.append_array(block.get("items", []))
		return out

class gutter_shots extends "res://tools/shots/scenario.gd":


	const PREFIX := "issue-970"


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("%s Evidence" % PREFIX, "generated", "fixture_days", 970)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		_measure(league, "pending-open")
		await _shot_named("hub-pending-1600", func(img: Image) -> String: return "%s-%s-%d" % [PREFIX, "hub-pending-1600", img.get_width()], 3)
		for i in range(8):
			season.advance()
		var played := _played_day(season)
		print("PLAYED day=", played)
		if played == "":
			print("EXIT no played day")
			quit()
			return
		season.save.set_date(played)
		season.record.report.memo.clear()
		league.screen.refresh()
		await _frames(3)
		_measure(league, "played")
		await _shot_named("hub-played-1600", func(img: Image) -> String: return "%s-%s-%d" % [PREFIX, "hub-played-1600", img.get_width()], 3)
		league.screen.click("calendar")
		await _frames(3)
		await _shot_named("calendar-played-1600", func(img: Image) -> String: return "%s-%s-%d" % [PREFIX, "calendar-played-1600", img.get_width()], 3)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		await _frames(3)
		league.screen.click("europe")
		await _frames(3)
		await _shot_named("europe", func(img: Image) -> String: return "%s-%s-%d" % [PREFIX, "europe", img.get_width()], 3)
		_measure_europe(league)
		print("EXIT")
		quit()

	func _played_day(season: LeagueSeason) -> String:
		var best := ""
		for date in season.record.fixtures.dates():
			var played := 0
			for fx in season.record.fixtures.on(date):
				if str(fx["status"]) == "played":
					played += 1
			if played >= 8:
				best = str(date)
		return best

	func _measure(league: LeagueHost, tag: String) -> void:
		var strip: PlanRowStrip = league.screen.sheets.hub.strip
		print("MEASURE ", tag, " vp=", league.screen.design_vp(), " lead=", strip._lead,
			" trail=", strip._trail)
		for i in range(strip._rows.size()):
			var row := strip._rows[i] as PlanRow
			if not row.visible:
				continue
			print("  planrow ", i, " kind=", row.kind, " kick=", row._kick.text,
				" vis=", row._kick.visible, " x=", row._kick.position.x,
				" w=", row._kick.size.x, " home_x=", row._home.position.x,
				" head_x=", row._home_head.position.x)
			break
		for i in range(strip._cards.size()):
			var card := strip._cards[i] as PlanCompactCard
			if not card.visible:
				continue
			print("  card ", i, " home_x=", card._home.position.x,
				" score_x=", card._score.position.x)
			break

	func _measure_europe(league: LeagueHost) -> void:
		var strip: PlanRowStrip = league.screen.sheets.europe.body.strip
		print("EUROPE vp=", league.screen.design_vp(), " lead=", strip._lead)
		for i in range(strip._rows.size()):
			var row := strip._rows[i] as PlanRow
			if not row.visible:
				continue
			print("  euro row ", i, " kind=", row.kind, " kick=", row._kick.text,
				" vis=", row._kick.visible, " x=", row._kick.position.x,
				" w=", row._kick.size.x, " home_x=", row._home.position.x)
			break
		for i in range(strip._cards.size()):
			var card := strip._cards[i] as PlanCompactCard
			if not card.visible:
				continue
			print("  euro card ", i, " home_x=", card._home.position.x)
			break

class result_chips_shots extends "res://tools/shots/scenario.gd":


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		await _desktop()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Result Chips Evidence", "generated", "fixture_days", 2026,
			["PL", "LL"])
		if season == null:
			print("CHIPS no season")
			quit()
			return
		league.show_season(season)
		await _frames(4)
		league.screen.refresh()
		await _frames(2)
		league.screen.click("continue")
		await _frames(4)
		await _shot("result_chips_mixed_desktop", 4)
		_print_chips("mixed desktop")
		league.screen.body.scroll_to(420.0)
		await _frames(3)
		await _shot("result_chips_scrolled_desktop", 4)
		league.screen.body.scroll_to(0.0)
		await _frames(2)
		league.screen.click("resultleague:LL")
		await _frames(3)
		await _shot("result_chips_ll_desktop", 4)
		_print_chips("ll desktop")
		league.screen.click("resultleague:LL")
		await _frames(2)
		season.set_interest("ENG-ARS1", true)
		league.screen.refresh()
		await _frames(3)
		league.screen.click("resultinterest")
		await _frames(3)
		await _shot("result_chips_interest_desktop", 4)
		_print_chips("interest desktop")
		league.screen.click("resultinterest")
		season.set_interest("ENG-ARS1", false)
		league.screen.refresh()
		await _frames(2)
		await _phone()
		league.screen.refresh()
		await _frames(3)
		await _shot("result_chips_mixed_phone", 4)
		_print_chips("mixed phone")
		league.detach_season()
		league.close()
		await _frames(2)
		quit()

	func _print_chips(label: String) -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var chips: Array = []
		var rows := 0
		for b in screen.buttons:
			var id := str(b["id"])
			if id.begins_with("resultleague:") or id == "resultinterest":
				var r: Rect2 = b["rect"]
				chips.append("%s=%.0fx%.0f@%.0f,%.0f" % [id, r.size.x, r.size.y, r.position.x,
					r.position.y])
			elif id.begins_with("match:"):
				rows += 1
		print("CHIPS %s vp=%s touch=%s rows=%d %s" % [label, str(vp), str(screen.touch), rows,
			" ".join(PackedStringArray(chips))])

	func _desktop() -> void:
		scene.dev.ui_scale = 1.0
		scene._sync_overlay_scale()
		await _frames(2)

	func _phone() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene._sync_overlay_scale()
		await _frames(2)

class results_score_shots extends "res://tools/shots/scenario.gd":


	const SEED := 4050
	const NAME := "Results Score Evidence"


	var league: LeagueHost = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		league = scene.menus.league
		var season := LeagueSeason.create(NAME, "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		league.show_season(season)
		await _frames(2)
		league.screen.click("continue")
		await _frames(3)
		print("RESULTS mode=", league.screen.mode, " rows=", league.screen.state.roundup.size())
		await _scale(0.0)
		await _shot("issue-405-results-desktop", 5)
		_report_cards("results-desktop", league.screen)
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _shot("issue-405-results-phone", 5)
		_report_cards("results-phone", league.screen)

		await _scale(0.0)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		await _frames(3)
		var day := str(season.state()["date"])
		var held := str(league.screen.current_view()["plan"][0]["id"])
		league.screen.click("toggle:" + held)
		league.screen.click("continue")
		await _frames(2)
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")
		await _frames(2)
		print("WATCH date=", day, " fixture=", held, " paused=", scene.paused)
		scene.engine.half = 2
		scene.engine.clock = 5399.0
		scene.engine.added[1] = 0.0
		var guard := 0
		while scene.engine.phase != "full_time" and guard < 400:
			scene._advance_ticks(600)
			scene._post_tick()
			if scene.engine.phase == "half_time":
				scene.engine.begin_second_half()
			guard += 1
		scene._process(0.016)
		await _frames(2)
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = true
		scene._input(key)
		await _frames(3)
		print("HUB mode=", league.screen.mode, " holding=", league.is_holding(),
			" date=", str(season.state()["date"]))
		await _scale(0.0)
		await _shot("issue-405-hub-played-desktop", 5)
		_report_cards("hub-played-desktop", league.screen)
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _shot("issue-405-hub-played-phone", 5)
		await _scale(0.0)
		LeagueDoors.open_calendar(league.screen)
		await _frames(3)
		await _shot("issue-405-calendar-desktop", 5)
		_report_cards("calendar-desktop", league.screen)
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _shot("issue-405-calendar-phone", 5)
		await _mixed_day()
		print("EXIT ok")
		quit()

	func _mixed_day() -> void:
		await _scale(0.0)
		var world := LeagueSeason.create("Mixed Day Evidence", "generated", "fixture_days", SEED + 7,
			["PL", "LL"])
		if world == null:
			print("MIXED could not create a two-league season")
			return
		league.show_season(world)
		await _frames(3)
		league.screen.click("continue")
		await _frames(3)
		print("MIXED mode=", league.screen.mode, " rows=", league.screen.state.roundup.size())
		await _shot("issue-680-results-mixed-desktop", 5)
		_report_cards("results-mixed-desktop", league.screen)
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _shot("issue-680-results-mixed-phone", 5)
		_report_cards("results-mixed-phone", league.screen)
		await _scale(0.0)
		var first := str((league.screen.state.roundup[0]["fixture"] as Dictionary)["id"])
		league.screen.click("match:" + first)
		await _frames(3)
		print("REPORT mode=", league.screen.mode, " fixture=", first,
			" shown=", str((league.screen.state.report.get("fixture", {}) as Dictionary).get("id", "")))
		await _shot("issue-680-results-report-open", 5)

	func _report_cards(pose: String, screen) -> void:
		var bold: Font = UiChrome.fonts()["bold"]
		var out: Array = ["vp=%s" % screen.design_vp()]
		for item in screen.buttons:
			if str(item.get("id")) in ["continue", "back"]:
				out.append("%s=%s" % [str(item["id"]), str(item["rect"])])
		var kinds := {}
		for item in screen.body.content:
			var kind := str(item.get("kind", ""))
			kinds[kind] = int(kinds.get(kind, 0)) + 1
			if not kind in ["result", "fixture", "row"]:
				continue
			var rect: Rect2 = item["rect"]
			var fx: Dictionary = item.get("report", {}).get("fixture", item.get("fixture", {}))
			if str(fx.get("status", "")) != "played":
				continue
			var score := "%d  –  %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
			var w: float = UiChrome.text_width(bold, score, 13)
			if kind == "result":
				var bands := LeagueReportSheet.compact_bands(rect)
				out.append("result %s w=%.1f home_band=%.1f mid=%.1f center=%.1f away_r=%.1f" % [
					str(rect), w, float(bands["home_x"]), float(bands["score_x"]),
					rect.get_center().x, float(bands["away_r"])])
				continue
			var right: float = LeagueBlock.score_x(rect)
			out.append("%s %s w=%.1f right_band=%.1f..%.1f" % [kind, str(rect), w, right - w, right])
		out.append("kinds=%s" % str(kinds))
		print("CARDS ", pose, " ", " | ".join(PackedStringArray(out)))

	func _scale(ui_scale: float) -> void:
		scene.dev.ui_scale = ui_scale
		scene._sync_overlay_scale()
		await _frames(3)
		var screen = scene.menus.league.screen
		if screen != null and screen.is_open():
			screen.refresh()
			await _frames(3)

class stats_board_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the stats screen as a Control tree (#514).
	##
	## Boots the real game scene, builds a generated season and plays six matchdays
	## so the board carries filters, day rows and leaders, opens the stats screen and
	## shoots the desktop and handset readings.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=stats_board_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=stats_board_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 5141


	var design: Vector2i = Vector2i(1600, 900)
	var scale: int = 1
	var touch := false

	func _initialize() -> void:
		_parse_args()
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Stats Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 6 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		_pose(league)
		await _frames(3)
		await _shot("issue514_stats_hub_%s" % _tag())
		league.screen.click("nav:stats")
		league.screen.refresh()
		await _frames(3)
		print("MODE ", league.screen.mode)
		_report(league.screen)
		await _shot("issue514_stats_%s" % _tag())
		var chips: Array = []
		for item in league.screen.buttons:
			if str(item.get("kind", "")) == "chip":
				chips.append(str(item["id"]))
		if not chips.is_empty():
			league.screen.click(str(chips[0]))
			league.screen.refresh()
			await _frames(3)
			await _shot("issue514_stats_filtered_%s" % _tag())
		print("EXIT ok")
		quit()

	func _tag() -> String:
		return "phone" if touch else "desktop"

	func _pose(league: LeagueHost) -> void:
		var factor := float(scale)
		scene.chrome_scale = factor
		league.layer.transform = Transform2D.IDENTITY.scaled(Vector2(factor, factor))
		league.screen.ui_scale = factor
		league.screen.touch = touch
		league.screen.refresh()

	func _report(screen) -> void:
		var ids: Array = []
		for item in screen.buttons:
			if str(item.get("id", "")) != "":
				ids.append(str(item["id"]))
		print("DOORS ", ", ".join(PackedStringArray(ids)))
		var strip = screen.sheets.stats.strip
		print("STRIP nodes=", strip.get_child_count(), " size=", strip.size)

	func _parse_args() -> void:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--design="):
				var parts: PackedStringArray = arg.trim_prefix("--design=").split("x")
				if parts.size() == 2:
					design = Vector2i(int(parts[0]), int(parts[1]))
			elif arg.begins_with("--scale="):
				scale = int(arg.trim_prefix("--scale="))
			elif arg.begins_with("--touch="):
				touch = arg.trim_prefix("--touch=") == "1"

class competition_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #209 (one match names one competition) and #207 (a table
	## place is a real ordinal).
	##
	## Boots the real game scene and shoots:
	##
	##   * the fixture picker's briefing, which is a **friendly** end to end,
	##   * a league Watch's briefing, which names the competition and the round,
	##   * the broadcast's fixture panel for the same friendly, then for the same
	##     league fixture — one binding, two answers, never both at once,
	##   * the club strip's table place, printed as an ordinal.
	##
	## Writes a PNG per pose into `res://shots/` and prints the copy it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=competition_shots


	const SEED := 2031


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Billing Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		# Two played rounds so the strip has a real table place to print.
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
		var home := str(fixture["home_club_id"])
		var away := str(fixture["away_club_id"])
		# A league watch: the briefing names the competition and the round.
		scene.prematch.ask(PreMatchModel.build(home, away, fixture, season), Callable(), Callable())
		await _shot("issue209_briefing_league", 6)
		_print_caption(scene.prematch.screen.view, "league briefing")
		season.save.set_date(str(fixture["kickoff"]))
		season.save.set_matchday(int(fixture["matchday"]))
		league.show_season(season)
		season.set_watch(str(fixture["id"]), true)
		MatchBilling.bind_scene(scene, home, fixture)
		scene.prematch.close()
		await _frames(2)

		# The broadcast's fixture panel for the league fixture. The season sheet is
		# stood down first: it is a modal over the broadcast.
		league.close()
		await _frames(2)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene.paused = true
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _shot("issue209_card_league", 6)
		print("CARD    league=", HudTopBand.billing_name((scene.get("billing") if scene != null else null), scene.engine))

		# The picker's match: a friendly on every surface.
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		scene.prematch.screen.hold()
		await _shot("issue209_briefing_friendly", 6)
		_print_caption(scene.prematch.screen.view, "friendly briefing")
		scene.prematch.close()
		await _frames(2)
		scene.hud_layer.visible = true
		scene.paused = true
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _shot("issue209_card_friendly", 6)
		print("CARD    friendly=", HudTopBand.billing_name((scene.get("billing") if scene != null else null), scene.engine))

		# The place, as the strip prints it.
		print("STRIP   ", PreMatchScreen.strip_line(TeamData.get_team(home), 2, "W D L W W"))
		print("ORDINAL 1/2/3/11/21 -> ", PreMatchCopy.place(1), " ", PreMatchCopy.place(2), " ",
			PreMatchCopy.place(3), " ", PreMatchCopy.place(11), " ", PreMatchCopy.place(21))
		print("EXIT season=", season.save.slug)
		quit()

	func _print_caption(view: Dictionary, label: String) -> void:
		print("BRIEF   %s caption=%s competition=%s matchday=%d friendly=%s" % [
			label, str(view.get("caption", "")), str(view.get("competition", "")),
			int(view.get("matchday", 0)), str(view.get("friendly", false))])
		print("BRIEF   %s news=%s" % [label, str((view.get("news", {}) as Dictionary).get("line", ""))])

class league_save_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the LOAD LEAGUE row and the OVERWRITE SAVE? question
	## (#1340). Boots the real game, builds two saves in a scratch folder - a
	## three-tier pyramid and a UEFA run - then shoots:
	##
	##   * LOAD LEAGUE with the id badge, the last-saved clock and CURRENT,
	##   * the System sheet's OVERWRITE SAVE? for a copy that would take the open
	##     save's name from another save,
	##   * the wizard's OVERWRITE SAVE? for a create that would take a saved name.
	##
	## Writes a PNG per pose into `res://shots/` and prints the rows it painted.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=league_save_shots

	const DIR := "user://saves_shots_evidence"
	const SEED := 4242

	var league: LeagueHost = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		LeagueSave.dir = DIR
		_wipe_saves()
		league = scene.menus.league
		var first := LeagueSeason.create("Pyramid Run", "generated", "fixture_days", SEED,
			["PL", "CH", "L1"], false)
		var second := LeagueSeason.create("Europe Run", "generated", "fixture_days", SEED + 1,
			["PL"], false, [], true)
		if first == null or second == null:
			print("EXIT could not create the evidence saves")
			quit()
			return
		second.close()
		league.show_season(first)
		await _frames(3)
		league.screen.pages.open_load()
		league.screen.state.saves = LeagueSaveCatalog.list()
		league.screen.refresh()
		var target := ""
		for row in LeagueSaveCatalog.list():
			if str(row.get("name", "")) == "Europe Run":
				target = str(row.get("slug", ""))
		await _shot("issue1340_load_rows", 4)
		_print_rows(league)
		league.screen.pages.close()
		league.show_season(first)
		await _frames(3)
		league.screen.mode = LeagueScreen.MODE_SYSTEM
		league.screen.state.sys["naming"] = true
		league.screen.state.sys["name"] = "Europe Run"
		LeagueSystemActions.save_as(league.screen)
		await _shot("issue1340_save_as_question", 4)
		print("SAVE AS asked=", league.screen.overwrite.is_open(), " target=", target)
		league.screen.overwrite.cancel(league.screen)
		league.screen.pages.open_wizard()
		league.screen.state.wizard["name"] = "Europe Run"
		league.screen.refresh()
		LeagueDoors.press(league.screen, "create")
		await _shot("issue1340_create_question", 4)
		print("CREATE asked=", league.screen.overwrite.is_open())
		print("EXIT dir=", DIR)
		quit()

	func _wipe_saves() -> void:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
		for name in DirAccess.get_files_at(DIR):
			if name.ends_with(".sqlite"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR.path_join(name)))

	func _print_rows(host: LeagueHost) -> void:
		var rows: Array = []
		for panel in host.screen.sheets.load_sheet.board.controls("save_row"):
			if not (panel as Control).visible:
				continue
			var painted := panel as Control
			rows.append("%s | %s" % [(painted.get_node("Name") as Label).text,
				(painted.get_node("Line") as Label).text])
		print("ROWS ", " ; ".join(PackedStringArray(rows)))

class player_interest_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the Players of Interest sheet and the season brief
	## (#1377 / #1380). Boots the real game scene, stars a player, and writes the
	## desktop sheet, the search holding focus, and the same sheet at handheld
	## scale. Then rolls the season and captures the post-retirement brief when a
	## starred player retires. Prints the strip geometry so the evidence page
	## carries numbers too.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=player_interest_shots

	const SEED := 2044
	const CLUB := "ENG-MUN1"
	const QUERY := "mar"

	var league: LeagueHost = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		league = scene.menus.league
		var season := LeagueSeason.create("Players of Interest", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		season.advance()
		season.advance()
		league.show_season(season)
		var player_id := _top_player(CLUB)
		season.set_player_interest(player_id, true)
		league.screen.refresh()
		LeaguePanelDoors.nav(league.screen, "player_interest")
		league.screen.refresh()
		await _shot("ui1380_player_interest_desk", 4)
		_print_strip("desk")
		_type_query()
		await _shot("ui1380_player_interest_focus", 4)
		league.screen.focus.blur()
		league.screen.state.player_interest_query = ""
		league.screen.refresh()
		await h.scale_phone(func() -> void: _refresh())
		await _shot("ui1380_player_interest_phone", 4)
		_print_strip("phone")
		await h.scale_desktop(func() -> void: _refresh())
		await _brief(season, player_id)
		print("EXIT season=", season.save.slug, " starred=",
			season.record.player_interest.list())
		quit()

	func _refresh() -> void:
		if league.screen.mode == LeagueScreen.MODE_PLAYER_INTEREST:
			league.screen.refresh()

	func _type_query() -> void:
		league.screen.state.player_interest_query = QUERY
		league.screen.focus.take(LeagueFieldFocus.PLAYER_INTEREST,
			LeagueFieldFocus.field_rect(league.screen, LeagueFieldFocus.PLAYER_INTEREST),
			QUERY, float(league.screen.ui_scale))
		league.screen.refresh()

	func _brief(season: LeagueSeason, player_id: String) -> void:
		season.record.player_interest.note_retired(player_id,
			"Marcus Rashford", "Manchester United", 34, season.save.season_label())
		season.record.player_interest.set_starred(player_id, false)
		SeasonRollover.apply(season)
		if not LeaguePlayerBrief.has_updates(season):
			print("BRIEF skipped (no pending update)")
			return
		league.screen.mode = LeagueScreen.MODE_PLAYER_BRIEF
		league.screen.refresh()
		await _shot("ui1380_player_interest_brief", 4)

	func _top_player(club_id: String) -> String:
		var row := PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [club_id])
		return str(row.get("id", ""))

	func _print_strip(label: String) -> void:
		var strip: InterestBoard = league.screen.sheets.player_interest.strip
		var shown := 0
		for node in strip._players:
			if (node as Control).visible:
				shown += 1
		print("STRIP ", label, " query=", league.screen.state.player_interest_query,
			" size=", strip.size, " players=", shown,
			" results=", strip._results.size(), " removes=", strip._removes.size(),
			" field=", strip._field.get_rect(), " caret=", strip._caret.visible)


class storyline_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #1919: matchday headlines, row tags, Suggest
	## Watches and the Match Story header on a competitive matchweek.
	##
	## Builds a generated season, advances to the first day that offers a
	## storyline pick, then shoots the hub at desktop, landscape and portrait
	## sizes, the touch Suggest Watches band, the results roundup and one report.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=storyline_shots


	const SEED := 9219
	const DESKTOP := Vector2i(1600, 900)

	var league: LeagueHost = null

	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = DESKTOP
		DisplayServer.window_set_size(DESKTOP)
		boot()
		await _frames(3)
		league = scene.menus.league
		var season := LeagueSeason.create("Storyline Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while guard < 80 and not bool(MatchStorylines.day(
				str(season.save.current_date())).get("has_suggestions", false)):
			season.advance()
			guard += 1
		league.show_season(season)
		await _frames(3)
		_print_day(season)
		await _shot("issue-1919-hub-desktop", 6)
		await _pose(Vector2i(1460, 822), 2, true)
		await _shot("issue-1919-hub-landscape", 6)
		await _pose(Vector2i(720, 1280), 2, true)
		await _shot("issue-1919-hub-phone", 6)
		league.screen.click("suggest")
		await _frames(3)
		await _shot("issue-1919-hub-suggest-phone", 6)
		_reset_day(season)
		league.screen.click("continue")
		LeagueBusy.run_to_end(league.screen)
		await _frames(4)
		print("RESULTS mode=", league.screen.mode, " rows=",
			league.screen.state.roundup.size())
		await _shot("issue-1919-results-phone", 6)
		await _report_shot("issue-1919-report-phone", 6)
		await _pose(DESKTOP, 1, false)
		await _shot("issue-1919-results-desktop", 6)
		await _report_shot("issue-1919-report-desktop", 6)
		print("EXIT ok")
		quit()

	func _pose(size: Vector2i, factor: int, touch: bool) -> void:
		root.size = size
		DisplayServer.window_set_size(size)
		scene.chrome_scale = float(factor)
		league.layer.transform = Transform2D.IDENTITY.scaled(Vector2.ONE * float(factor))
		league.screen.ui_scale = float(factor)
		league.screen.touch = touch
		league.screen.refresh()
		await _frames(3)

	func _report_shot(name: String, settle: int) -> void:
		var first := ""
		for report in league.screen.state.roundup:
			first = str(((report as Dictionary).get("fixture", {}) as Dictionary).get("id", ""))
			break
		if first == "":
			print("SKIP %s (no report)" % name)
			return
		league.screen.pages.show_report(first)
		await _frames(4)
		await _shot(name, settle)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		await _frames(2)

	func _reset_day(season: LeagueSeason) -> void:
		var date := str(season.save.current_date())
		PLDatabase.execute("UPDATE league_fixture SET watched = 0, "
			+ "watch_choice = 'unset', suggested = 0 WHERE kickoff = ? "
			+ "AND status <> 'played';", [date])
		season.record.save.touch()
		season.state_changed.emit()
		league.screen.refresh()

	func _print_day(season: LeagueSeason) -> void:
		var date := str(season.save.current_date())
		var day := MatchStorylines.day(date)
		var entries: Dictionary = day.get("entries", {})
		var tags: Array = []
		for id in entries.keys():
			tags.append("%s=%s" % [str(id), str((entries[id] as Dictionary).get("tag", ""))])
		print("DAY %s headlines=%d can_suggest=%s %s" % [date,
			(day.get("headlines", []) as Array).size(),
			str(day.get("has_suggestions", false)), " ".join(PackedStringArray(tags))])

class greece_shots extends "res://tools/shots/scenario.gd":

	const SEED := 1886

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Greece Evidence", "generated", "fixture_days", SEED,
			["GSL", "GSL2"], true, ["Greece"])
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		var next_date := str(PLDatabase.row("SELECT MIN(kickoff) AS d FROM league_fixture "
			+ "WHERE competition_id = 'GSL' AND status <> 'played';").get("d", ""))
		if next_date != "":
			season.save.set_date(next_date)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		await _shot("greece_hub", 4)
		screen.click("table")
		await _shot("greece_table_split", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		screen.click("rules:open")
		await _shot("greece_rules_h2h", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		screen.click("nav:cups")
		await _frames(4)
		await _shot("greece_cups", 4)
		screen.click("cup:GFC")
		await _frames(4)
		screen.click("cupround:GFC:SF")
		await _frames(3)
		await _shot("greece_cup", 4)
		screen.click("cupbracket:GFC:SF")
		await _shot("greece_cup_bracket", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		screen.click("back")
		LeagueBusy.tick(screen)
		screen.click("nav:cups")
		await _frames(4)
		screen.click("cup:GSC")
		await _shot("greece_super_cup", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		var club_id := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'GSL' ORDER BY id LIMIT 1;").get("id", ""))
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, club_id)
		await _frames(5)
		_scroll_to(1600.0, "REGISTRATION", 220.0)
		await _frames(3)
		await _shot("greece_registration", 4)
		print("EXIT club=", club_id, " split=", not GreekSplit.locked(season.save, "GSL").is_empty())
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _prepare(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'GSL' "
				+ "AND matchday <= 26 AND status <> 'played' ORDER BY matchday, id;"):
			LeagueSeasonSim.fixture(season, row)
		GreekSplit.maybe_apply(season)
		GreekSplit.settle(season)
		for row in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'GSL' "
				+ "AND matchday BETWEEN 27 AND 29 AND status <> 'played' ORDER BY matchday, id;"):
			LeagueSeasonSim.fixture(season, row)
		season.record.standings.recompute()
		for round_id in ["R1", "R32", "R16", "QF", "SF"]:
			for fx in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'GFC' "
					+ "AND stage = ? AND status <> 'played' ORDER BY id, leg;", [round_id]):
				LeagueSeasonSim.fixture(season, fx)
		season.record.standings.recompute()

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		LeagueWizardActions.set_floor(screen, "Greece", "GSL2")
		LeagueWizardActions.open_floor(screen, "Greece")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Greece":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		await _shot("greece_wizard", 4)
		league.close()
		await _frames(3)

	func _scroll_to(_width: float, section: String, offset: float) -> void:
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

class austria_shots extends "res://tools/shots/scenario.gd":

	const SEED := 1901

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Austria Evidence", "generated", "fixture_days", SEED,
			["ABL", "AL2"], true, ["Austria"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		await _shot("austria_hub", 4)
		screen.click("table")
		await _frames(3)
		screen.click("tbl:league:ABL")
		await _frames(3)
		_print_table(screen, season, "ABL")
		await _shot("austria_table_split", 4)
		screen.click("tbl:league:AL2")
		await _frames(3)
		_print_table(screen, season, "AL2")
		await _shot("austria_table_al2_reserves", 4)
		screen.click("tbl:league:ABL")
		await _frames(2)
		screen.click("rules:open")
		await _frames(3)
		_print_rules(screen)
		await _shot("austria_rules", 4)
		screen.click("rules:playoff")
		await _frames(3)
		print("RULES playoff=%s focus=%s" % [
			str(screen.state.rules.get("playoff", "")),
			str(screen.state.rules.get("club_id", ""))])
		await _shot("austria_rules_playoff", 4)
		screen.click("rules:reset")
		await _frames(2)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("nav:cups")
		await _frames(4)
		_print_cups(season)
		await _shot("austria_cups", 4)
		screen.click("cup:OFC")
		await _frames(4)
		screen.click("cupround:OFC:R16")
		await _frames(3)
		await _shot("austria_cup_round", 4)
		screen.click("cupbracket:OFC:R16")
		await _frames(3)
		await _shot("austria_cup_bracket", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		season.save.set_date("2026-07-01")
		screen.click("nav:transfers")
		await _frames(4)
		_print_windows(season)
		await _shot("austria_transfers_summer", 4)
		season.save.set_date("2027-01-05")
		screen.refresh()
		await _frames(3)
		_print_windows(season)
		await _shot("austria_transfers_winter", 4)
		_finish(season)
		league.show_season(season, true)
		await _frames(8)
		_print_podium(screen, season)
		await _shot("austria_podium", 6)
		screen.body.scroll_to(minf(520.0, screen.body.max_scroll()))
		await _frames(3)
		await _shot("austria_podium_playoff", 6)
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _prepare(season: LeagueSeason) -> void:
		_mark_where("ABL", "matchday <= 22")
		season.record.standings.recompute()
		print("SPLIT installed=", AustrianSplit.maybe_apply(season))
		season.record.standings.recompute()
		_mark_where("ABL", "matchday > 22 AND matchday <= 24")
		_mark_where("AL2", "matchday <= 6")
		season.record.standings.recompute()
		for round_id in ["R1", "R32"]:
			for row in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'OFC' "
					+ "AND stage = ? AND status <> 'played' ORDER BY id, leg;", [round_id]):
				LeagueSeasonSim.fixture(season, row)
		season.record.standings.recompute()

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' ORDER BY id;",
				[competition_id]):
			_mark_played(row)

	func _mark_played(row: Dictionary) -> void:
		var id := str(row["id"])
		var key := abs(hash(id + str(row.get("home_club_id", ""))))
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE status <> 'played' ORDER BY id;"):
			_mark_played(row)
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Austria":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Austria", "AL2")
		LeagueWizardActions.open_floor(screen, "Austria")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Austria":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("austria_wizard", 4)
		league.close()
		await _frames(3)

	func _print_table(screen: LeagueScreen, season: LeagueSeason, competition_id: String) -> void:
		var rules := season.save.rules_for(competition_id)
		var filials: Array = []
		for row in season.record.standings.table(competition_id):
			if bool((row as Dictionary).get("filial", false)):
				filials.append("%s at %d" % [str((row as Dictionary)["club_name"]),
					int((row as Dictionary)["position"])])
		print("TABLE tab=%s bands=%s labels=%s filials=%s" % [
			str(screen.sheets.book.table.league_tab),
			str(LeagueTableChrome.bands_for(rules)),
			str(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(rules), true)),
			", ".join(PackedStringArray(filials))])

	func _print_rules(screen: LeagueScreen) -> void:
		var described: Dictionary = CompetitionProjectionRules.describe(screen.season, "ABL")
		print("RULES target=%s chain=%s playoff_places=%d" % [
			str(screen.state.rules.get("target", "")),
			str(described.get("tiebreakers", [])),
			int((described.get("places", {}) as Dictionary).get("europe_playoff_places", 0))])

	func _print_cups(season: LeagueSeason) -> void:
		var cups := LeagueCupActive.ids(season.save)
		print("CUPS %s" % str(cups))
		for cup in cups:
			var stages: Array = []
			for row in LeagueCup.rounds(str(cup)):
				stages.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s" % [str(cup), ", ".join(PackedStringArray(stages))])

	func _print_windows(season: LeagueSeason) -> void:
		var day := season.save.current_date()
		print("WINDOWS day=%s AUT=%s" % [day, str(MarketWindows.state(day, "AUT"))])
		for window in MarketWindows.windows("2026-27", "AUT"):
			var row: Dictionary = window
			print("WINDOW AUT %s %s -> %s" % [str(row.get("id", "")), str(row.get("open", "")),
				str(row.get("close", ""))])

	func _print_podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		var summary := season.summary()
		var bracket: Variant = summary.get(AustrianEuropePlayoff.KEY, {})
		var row := EuropePlayoffs.for_league(summary, "ABL")
		print("PODIUM status=%s mode=%s bracket=%s line=%s max_scroll=%.0f" % [
			str(season.state().get("status", "")), str(screen.mode),
			str((bracket as Dictionary).get("winner_club", "")) if bracket is Dictionary else "",
			str(row.get("text", "")), screen.body.max_scroll()])

class poland_shots extends "res://tools/shots/scenario.gd":

	const SEED := 1906

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Poland Evidence", "generated", "fixture_days", SEED,
			["EKS", "PL1"], true, ["Poland"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		await _shot("poland_hub", 4)
		screen.click("table")
		await _frames(3)
		screen.click("tbl:league:EKS")
		await _frames(3)
		_print_table(screen, season, "EKS")
		await _shot("poland_table_eks", 4)
		screen.click("tbl:league:PL1")
		await _frames(3)
		_print_table(screen, season, "PL1")
		await _shot("poland_table_pl1", 4)
		screen.click("tbl:league:EKS")
		await _frames(2)
		screen.click("rules:open")
		await _frames(3)
		_print_rules(screen)
		await _shot("poland_rules_h2h", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("nav:cups")
		await _frames(4)
		_print_cups(season)
		await _shot("poland_cups", 4)
		screen.click("cup:PP")
		await _frames(4)
		screen.click("cupround:PP:R1")
		await _frames(3)
		await _shot("poland_cup_round", 4)
		screen.click("cupbracket:PP:R1")
		await _frames(3)
		await _shot("poland_cup_bracket", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		screen.click("nav:cups")
		await _frames(4)
		screen.click("cup:SPP")
		await _frames(4)
		print("SUPER facts=%s" % str(WikiCup.facts("SPP", "F", {}, false)))
		await _shot("poland_super_cup", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		season.save.set_date("2026-07-01")
		screen.click("nav:transfers")
		await _frames(4)
		_print_windows(season)
		await _shot("poland_transfers_summer", 4)
		season.save.set_date("2027-01-20")
		screen.refresh()
		await _frames(3)
		_print_windows(season)
		await _shot("poland_transfers_winter", 4)
		_finish(season)
		league.show_season(season, true)
		await _frames(8)
		_print_podium(screen, season)
		await _shot("poland_podium", 6)
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(3)
		await _shot("poland_podium_playoff", 6)
		await _second_season(league, season)
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _second_season(league: LeagueHost, season: LeagueSeason) -> void:
		var winner := _placed("EKS", 6)
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
			+ "away_club_id, winner_club_id, home_goals, away_goals) "
			+ "VALUES ('PP', 'F', 0, ?, ?, ?, 2, 1);", [winner, _placed("EKS", 7), winner])
		var rolled := SeasonRollover.apply(season)
		print("ROLLOVER ok=%s winner=%s" % [str(rolled.get("ok", false)), winner])
		print("SUPER line=%s" % LeagueCupPools.field_line(season.save, "SPP"))
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		screen.click("nav:cups")
		await _frames(4)
		screen.click("cup:SPP")
		await _frames(4)
		await _shot("poland_super_cup_field", 4)
		screen.click("back")
		LeagueBusy.tick(screen)
		await _frames(2)
		scene.wiki_host.open_page_over_league(WikiModel.CUP, "SPP")
		await _frames(5)
		await _shot("poland_super_cup_page", 4)

	func _placed(competition_id: String, place: int) -> String:
		var season: LeagueSeason = LeagueSeason.active
		for row in season.record.standings.table(competition_id):
			if int(row.get("position", 0)) == place:
				return str(row.get("club_id", ""))
		return ""

	func _prepare(season: LeagueSeason) -> void:
		_mark_where("EKS", "matchday <= 12")
		_mark_where("PL1", "matchday <= 12")
		season.record.standings.recompute()
		for row in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'PP' "
				+ "AND stage = 'R1' AND status <> 'played' ORDER BY id, leg;"):
			LeagueSeasonSim.fixture(season, row)
		season.record.standings.recompute()

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' ORDER BY id;",
				[competition_id]):
			_mark_played(row)

	func _mark_played(row: Dictionary) -> void:
		var id := str(row["id"])
		var key := abs(hash(id + str(row.get("home_club_id", ""))))
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE status <> 'played' ORDER BY id;"):
			_mark_played(row)
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Poland":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Poland", "PL1")
		LeagueWizardActions.open_floor(screen, "Poland")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Poland":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("poland_wizard", 4)
		league.close()
		await _frames(3)

	func _print_table(screen: LeagueScreen, season: LeagueSeason, competition_id: String) -> void:
		var rules := season.save.rules_for(competition_id)
		print("TABLE tab=%s bands=%s labels=%s" % [
			str(screen.sheets.book.table.league_tab),
			str(LeagueTableChrome.bands_for(rules)),
			str(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(rules), true))])

	func _print_rules(screen: LeagueScreen) -> void:
		var described: Dictionary = CompetitionProjectionRules.describe(screen.season, "EKS")
		print("RULES target=%s chain=%s notes=%s" % [
			str(screen.state.rules.get("target", "")),
			str(described.get("tiebreakers", [])), str(described.get("notes", []))])

	func _print_cups(season: LeagueSeason) -> void:
		var cups := LeagueCupActive.ids(season.save)
		print("CUPS %s" % str(cups))
		for cup in cups:
			var stages: Array = []
			for row in LeagueCup.rounds(str(cup)):
				stages.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s" % [str(cup), ", ".join(PackedStringArray(stages))])

	func _print_windows(season: LeagueSeason) -> void:
		var day := season.save.current_date()
		print("WINDOWS day=%s POL=%s" % [day, str(MarketWindows.state(day, "POL"))])
		for window in MarketWindows.windows("2026-27", "POL"):
			var row: Dictionary = window
			print("WINDOW POL %s %s -> %s" % [str(row.get("id", "")), str(row.get("open", "")),
				str(row.get("close", ""))])

	func _print_podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		var summary := season.summary()
		var playoffs: Variant = summary.get("playoffs", {})
		var note: Dictionary = (playoffs as Dictionary).get("PL1", {}) if playoffs is Dictionary else {}
		print("PODIUM status=%s mode=%s playoff=%s max_scroll=%.0f" % [
			str(season.state().get("status", "")), str(screen.mode), str(note.get("text", "")),
			screen.body.max_scroll()])


class denmark_shots extends "res://tools/shots/scenario.gd":

	const SEED := 2356

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Denmark Evidence", "generated", "fixture_days", SEED,
			["DSL", "DSL2"], true, ["Denmark"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		await _shot("denmark_hub", 4)
		screen.click("table")
		await _frames(3)
		screen.click("tbl:league:DSL")
		await _frames(3)
		_print_table(screen, season, "DSL")
		await _shot("denmark_table_dsl", 4)
		screen.click("tbl:league:DSL2")
		await _frames(3)
		_print_table(screen, season, "DSL2")
		await _shot("denmark_table_dsl2", 4)
		await _touch(true)
		await _shot("denmark_phone_table", 4)
		await _touch(false)
		screen.click("tbl:league:DSL")
		await _frames(2)
		screen.click("rules:open")
		await _frames(3)
		_print_rules(screen)
		await _shot("denmark_rules", 4)
		screen.click("rules:playoff")
		await _frames(3)
		print("RULES playoff=%s focus=%s" % [
			str(screen.state.rules.get("playoff", "")),
			str(screen.state.rules.get("club_id", ""))])
		await _shot("denmark_rules_playoff", 4)
		await _touch(true)
		await _shot("denmark_phone_rules", 4)
		await _touch(false)
		screen.click("rules:reset")
		await _frames(2)
		await _back(screen, 2)
		screen.click("nav:cups")
		await _frames(4)
		_print_cups(season)
		await _shot("denmark_cups", 4)
		screen.click("cup:DBP")
		await _frames(4)
		screen.click("cupround:DBP:QF")
		await _frames(3)
		await _shot("denmark_cup_round", 4)
		screen.click("cupbracket:DBP:QF")
		await _frames(3)
		await _shot("denmark_cup_bracket", 4)
		await _back(screen, 2)
		screen.click("nav:europe")
		await _frames(4)
		await _shot("denmark_europe", 4)
		await _back(screen, 1)
		season.save.set_date("2026-07-01")
		screen.click("nav:transfers")
		await _frames(4)
		_print_windows(season)
		await _shot("denmark_transfers_summer", 4)
		season.save.set_date("2027-01-05")
		screen.refresh()
		await _frames(3)
		_print_windows(season)
		await _shot("denmark_transfers_winter", 4)
		_finish(season)
		league.show_season(season, true)
		await _frames(8)
		_print_podium(screen, season)
		await _shot("denmark_podium", 6)
		screen.body.scroll_to(minf(520.0, screen.body.max_scroll()))
		await _frames(3)
		await _shot("denmark_podium_playoff", 6)
		await _touch(true)
		await _shot("denmark_phone_podium", 6)
		await _touch(false)
		await _encyclopedia()
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _prepare(season: LeagueSeason) -> void:
		_mark_where("DSL", "matchday <= 22")
		season.record.standings.recompute()
		print("SPLIT dsl installed=", DanishSplit.maybe_apply(season, "DSL"))
		_mark_where("DSL", "matchday > 22 AND matchday <= 24")
		_mark_where("DSL2", "matchday <= 22")
		season.record.standings.recompute()
		print("SPLIT dsl2 installed=", DanishSplit.maybe_apply(season, "DSL2"))
		_mark_where("DSL2", "matchday > 22 AND matchday <= 24")
		season.record.standings.recompute()
		for round_id in ["R1", "R2", "R16"]:
			for row in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = 'DBP' "
					+ "AND stage = ? AND status <> 'played' ORDER BY id, leg;", [round_id]):
				LeagueSeasonSim.fixture(season, row)
		season.record.standings.recompute()

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' ORDER BY id;",
				[competition_id]):
			var id := str(row["id"])
			var key := abs(hash(id + str(row.get("home_club_id", ""))))
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id FROM league_fixture "
				+ "WHERE status <> 'played' ORDER BY id;"):
			var id := str(row["id"])
			var key := abs(hash(id + str(row.get("home_club_id", ""))))
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Denmark":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Denmark", "DSL2")
		LeagueWizardActions.open_floor(screen, "Denmark")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Denmark":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("denmark_wizard", 4)
		league.close()
		await _frames(3)

	func _touch(on: bool) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = on
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0) if on else 0.0
		scene._sync_overlay_scale()
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.refresh()
		await _frames(2)

	func _back(screen: LeagueScreen, times: int) -> void:
		for _i in range(times):
			screen.click("back")
			LeagueBusy.tick(screen)
			await _frames(2)

	func _print_table(screen: LeagueScreen, season: LeagueSeason, competition_id: String) -> void:
		var rules := season.save.rules_for(competition_id)
		var bands := LeagueTableChrome.bands_for(rules, competition_id)
		var split: Variant = LeagueTableSplits.divider({"rules": rules,
			"league_tab": competition_id}, LeagueTableSort.new(),
			season.record.standings.table(competition_id))
		print("TABLE tab=%s bands=%s labels=%s divider=%s" % [
			str(screen.sheets.book.table.league_tab), str(bands),
			str(LeagueTableChrome.labels_for(bands, true)),
			str((split as Dictionary).get("label", ""))])

	func _print_rules(screen: LeagueScreen) -> void:
		var described: Dictionary = CompetitionProjectionRules.describe(screen.season, "DSL")
		var projected: Dictionary = CompetitionProjection.project(screen.season, "DSL")
		var rows: Array = projected.get("rows", [])
		print("RULES target=%s chain=%s host=%s guest=%s" % [
			str(screen.state.rules.get("target", "")),
			str(described.get("tiebreakers", [])),
			str((rows[2] as Dictionary).get("destination", "")) if rows.size() > 2 else "",
			str((rows[6] as Dictionary).get("destination", "")) if rows.size() > 6 else ""])

	func _print_cups(season: LeagueSeason) -> void:
		var cups := LeagueCupActive.ids(season.save)
		print("CUPS %s" % str(cups))
		for cup in cups:
			var stages: Array = []
			for row in LeagueCup.rounds(str(cup)):
				stages.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s" % [str(cup), ", ".join(PackedStringArray(stages))])

	func _print_windows(season: LeagueSeason) -> void:
		var day := season.save.current_date()
		print("WINDOWS day=%s DEN=%s" % [day, str(MarketWindows.state(day, "DEN"))])
		for window in MarketWindows.windows("2026-27", "DEN"):
			var row: Dictionary = window
			print("WINDOW DEN %s %s -> %s" % [str(row.get("id", "")), str(row.get("open", "")),
				str(row.get("close", ""))])

	func _print_podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		var summary := season.summary()
		var bracket: Variant = summary.get(DanishEuropePlayoff.KEY, {})
		var row := EuropePlayoffs.for_league(summary, "DSL")
		print("PODIUM status=%s mode=%s bracket=%s line=%s max_scroll=%.0f" % [
			str(season.state().get("status", "")), str(screen.mode),
			str((bracket as Dictionary).get("winner_club", "")) if bracket is Dictionary else "",
			str(row.get("text", "")), screen.body.max_scroll()])

	func _encyclopedia() -> void:
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, "DSL")
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.touch = screen.touch
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "LEAGUE TABLE":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 60.0, 0.0))
				break
		await _frames(3)
		await _shot("denmark_wiki_league", 4)


class scotland_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #2426: the four-tier SPFL setup cascade, the
	## SL1/SL2 switcher codes, SCH/SL1/SL2 table bands and inactive-tier
	## provisional labels, the lower play-off rules callouts, SCUP/SLC cup
	## views, the lower play-off podium brackets and the encyclopedia at
	## desktop and phone widths.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=scotland_shots


	const SEED := 2426
	const FULL := ["SPL", "SCH", "SL1", "SL2"]

	var league: LeagueHost = null

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		league = scene.menus.league
		var season := LeagueSeason.create("Scotland Evidence", "generated", "fixture_days", SEED,
			FULL, true, ["Scotland"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		await _shot("scotland_hub", 4)
		await _tables(screen, season)
		await _rules(screen, season)
		await _cups(screen, season)
		await _inactive_table(screen, season)
		_finish(season)
		await _podium(screen, season)
		await _wiki("SL1", "scotland_wiki_sl1")
		await _wiki("SL2", "scotland_wiki_sl2")
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _wizard() -> void:
		var host: LeagueHost = scene.menus.league
		host.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = host.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Scotland":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Scotland", "SL2")
		LeagueWizardActions.open_floor(screen, "Scotland")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Scotland":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("scotland_wizard", 4)
		await _touch(true)
		await _shot("scotland_phone_wizard", 4)
		await _touch(false)
		host.close()
		await _frames(3)

	func _prepare(season: LeagueSeason) -> void:
		for cid in FULL:
			_mark_where(cid, "matchday <= 8")
		season.record.standings.recompute()

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' ORDER BY id;",
				[competition_id]):
			_mark_played(row)

	func _mark_played(row: Dictionary) -> void:
		var id := str(row["id"])
		var key := abs(hash(id + str(row.get("home_club_id", ""))))
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])

	func _tables(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("table")
		await _frames(3)
		for pair in [["SPL", "scotland_table_spl"], ["SCH", "scotland_table_sch"],
				["SL1", "scotland_table_sl1"], ["SL2", "scotland_table_sl2"]]:
			screen.click("tbl:league:%s" % pair[0])
			await _frames(3)
			_print_table(screen, season, str(pair[0]))
			await _shot(str(pair[1]), 4)
		await _touch(true)
		for pair in [["SCH", "scotland_phone_table_sch"], ["SL1", "scotland_phone_table_sl1"],
				["SL2", "scotland_phone_table_sl2"]]:
			screen.click("tbl:league:%s" % pair[0])
			await _frames(3)
			_print_table(screen, season, str(pair[0]))
			await _shot(str(pair[1]), 4)
		await _touch(false)

	func _rules(screen: LeagueScreen, season: LeagueSeason) -> void:
		var shots := {"SCH": "scotland_rules_sch", "SL1": "scotland_rules_sl1",
			"SL2": "scotland_rules_sl2"}
		if str(screen.mode) != LeagueScreen.MODE_TABLE:
			screen.click("table")
			await _frames(3)
		for cid in ["SCH", "SL1", "SL2"]:
			screen.click("tbl:league:%s" % cid)
			await _frames(3)
			screen.click("rules:open")
			await _frames(3)
			_print_rules(screen, cid)
			await _shot(str(shots[cid]), 4)
			if cid == "SL2":
				await _touch(true)
				await _shot("scotland_phone_rules_sl2", 4)
				await _touch(false)
			screen.click("rules:reset")
			await _frames(2)
			await _back(screen, 1)

	func _cups(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:cups")
		await _frames(4)
		_print_cups(season)
		await _shot("scotland_cups", 4)
		var scup_round := _cup_round("SCUP")
		screen.click("cup:SCUP")
		await _frames(4)
		screen.click("cupround:SCUP:%s" % scup_round)
		await _frames(3)
		await _shot("scotland_cup_scup", 4)
		screen.click("cupbracket:SCUP:%s" % scup_round)
		await _frames(3)
		await _shot("scotland_cup_scup_bracket", 4)
		await _touch(true)
		await _shot("scotland_phone_cup_scup", 4)
		await _touch(false)
		await _back(screen, 2)
		screen.click("nav:cups")
		await _frames(4)
		var slc_round := _cup_round("SLC")
		screen.click("cup:SLC")
		await _frames(4)
		screen.click("cupround:SLC:%s" % slc_round)
		await _frames(3)
		await _shot("scotland_cup_slc", 4)
		await _back(screen, 2)

	func _cup_round(cup: String) -> String:
		var rounds: Array = LeagueCup.rounds(cup)
		if rounds.is_empty():
			return "R1"
		return str((rounds[0] as Dictionary).get("id", "R1"))

	func _inactive_table(screen: LeagueScreen, season: LeagueSeason) -> void:
		_set_actives(season, ["SPL", "SCH"])
		if str(screen.mode) != LeagueScreen.MODE_TABLE:
			screen.click("table")
			await _frames(3)
		screen.click("tbl:league:SCH")
		await _frames(3)
		_print_inactive(season)
		await _shot("scotland_table_sch_inactive", 4)
		await _touch(true)
		await _shot("scotland_phone_table_sch_inactive", 4)
		await _touch(false)
		screen.click("rules:open")
		await _frames(3)
		_print_rules(screen, "SCH")
		await _shot("scotland_rules_sch_inactive", 4)
		await _touch(true)
		await _shot("scotland_phone_rules_sch_inactive", 4)
		await _touch(false)
		screen.click("rules:reset")
		await _frames(2)
		await _back(screen, 1)
		_set_actives(season, FULL)
		screen.refresh()
		await _frames(3)

	func _set_actives(season: LeagueSeason, keep: Array) -> void:
		PLDatabase.transaction("BEGIN TRANSACTION;")
		for cid in FULL:
			PLDatabase.execute(
				"UPDATE save_competition SET active = ? WHERE competition_id = ?;",
				[1 if keep.has(cid) else 0, str(cid)])
		PLDatabase.transaction("COMMIT;")
		season.save.put_meta("competitions", ",".join(PackedStringArray(keep)))
		season.save.reload()
		season.rules_by = season.save.rules_by
		season.rules = season.save.rules
		season.record.standings.recompute()
		PLDatabase.invalidate_caches()

	func _finish(season: LeagueSeason) -> void:
		_mark_all_played()
		season.record.standings.recompute()
		TwoBandSplit.clear(season, "SPL")
		print("SPLIT installed=", TwoBandSplit.maybe_apply(season, "SPL"))
		_mark_all_played()
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()

	func _mark_all_played() -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE status <> 'played' ORDER BY id;"):
			_mark_played(row)

	func _podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		league.show_season(season, true)
		await _frames(8)
		_print_podium(screen, season)
		await _shot("scotland_podium", 6)
		await _scroll_to_needle(screen, "SPFL LOWER PLAY-OFF", 0)
		await _shot("scotland_podium_playoff_sl1", 6)
		await _scroll_to_needle(screen, "SPFL LOWER PLAY-OFF", 1)
		await _shot("scotland_podium_playoff_sl2", 6)
		await _touch(true)
		await _scroll_to_needle(screen, "SPFL LOWER PLAY-OFF", 1)
		await _shot("scotland_phone_podium_sl2", 6)
		await _touch(false)

	func _scroll_to_needle(screen: LeagueScreen, needle: String, index: int) -> bool:
		var matches: Array = []
		if screen.body.content_layer != null:
			_labels_under(screen.body.content_layer, needle, matches)
		if matches.is_empty():
			print("SCROLL skip %s (no label)" % needle)
			return false
		var node: Node = matches[clampi(index, 0, matches.size() - 1)]
		var y := _offset_y(node, screen.body.content_layer)
		screen.body.scroll_to(maxf(y - LeagueChrome.HEADER - 40.0, 0.0))
		print("SCROLL %s count=%d index=%d y=%.0f scroll=%.0f max=%.0f" % [
			needle, matches.size(), index, y, screen.body.scroll, screen.body.max_scroll()])
		return true

	func _labels_under(node: Node, needle: String, out: Array) -> void:
		if node is Label and str((node as Label).text).contains(needle):
			out.append(node)
		for child in node.get_children():
			_labels_under(child, needle, out)

	func _offset_y(node: Node, root: Node) -> float:
		var y := 0.0
		var current := node
		while current != null and current != root:
			if current is Control:
				y += (current as Control).position.y
			current = current.get_parent()
		return y

	func _wiki(competition_id: String, shot_name: String) -> void:
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, competition_id)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.touch = screen.touch
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "LEAGUE TABLE":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 60.0, 0.0))
				break
		await _frames(3)
		await _shot(shot_name, 4)

	func _touch(on: bool) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = on
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0) if on else 0.0
		scene._sync_overlay_scale()
		await _frames(2)
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.refresh()
		await _frames(2)

	func _back(screen: LeagueScreen, times: int) -> void:
		for _i in range(times):
			screen.click("back")
			LeagueBusy.tick(screen)
			await _frames(2)

	func _short_name(competition_id: String) -> String:
		return str(PLDatabase.row(
			"SELECT short_name FROM competition WHERE id = ?;", [competition_id])
			.get("short_name", ""))

	func _print_table(screen: LeagueScreen, season: LeagueSeason, competition_id: String) -> void:
		var rules := season.save.rules_for(competition_id)
		var bands := LeagueTableChrome.bands_for(rules, competition_id)
		print("TABLE tab=%s bands=%s labels=%s switcher=%s" % [
			str(screen.sheets.book.table.league_tab), str(bands),
			str(LeagueTableChrome.labels_for(bands, true)),
			LeagueCompetitionLabels.competition_code(
				{"id": competition_id, "short_name": _short_name(competition_id)})])

	func _print_rules(screen: LeagueScreen, target: String) -> void:
		var described: Dictionary = CompetitionProjectionRules.describe(screen.season, target)
		print("RULES target=%s/%s notes=%s" % [
			str(screen.state.rules.get("target", "")), target,
			str(described.get("special", []))])

	func _print_cups(season: LeagueSeason) -> void:
		var cups := LeagueCupActive.ids(season.save)
		print("CUPS %s" % str(cups))
		for cup in cups:
			var stages: Array = []
			for row in LeagueCup.rounds(str(cup)):
				stages.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s" % [str(cup), ", ".join(PackedStringArray(stages))])

	func _print_inactive(season: LeagueSeason) -> void:
		print("INACTIVE actives=%s" % str(season.save.competition_ids()))
		var rows: Array = CompetitionProjection.project(season, "SCH").get("rows", [])
		for raw in rows:
			var row: Dictionary = raw
			if not int(row.get("position", 0)) in [1, 2, 9, 10]:
				continue
			print("PROJECT SCH pos=%d band=%s provisional=%s label=%s reason=%s" % [
				int(row.get("position", 0)), str(row.get("band", "")),
				str(row.get("provisional", false)), str(row.get("label", "")),
				str(row.get("reason", ""))])

	func _print_podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		var summary := season.summary()
		var brackets: Dictionary = summary.get("playoffs", {})
		print("PODIUM status=%s mode=%s brackets=%s max_scroll=%.0f" % [
			str(season.state().get("status", "")), str(screen.mode),
			str(brackets.keys()), screen.body.max_scroll()])
		for cid in ["SL1", "SL2"]:
			var note: Dictionary = brackets.get(cid, {})
			print("PODIUM %s format=%s text=%s winner=%s" % [cid, str(note.get("format", "")),
				str(note.get("text", "")), str(note.get("winner_club", ""))])


class sweden_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #2367: Sweden in the New League cascade, the
	## calendar-year hub and ASV/SUP tables, SvFF rules notes, Svenska Cupen
	## final venue, Europe source caption, Transfer Hub windows, podium play-off
	## lines and encyclopedia pages at desktop and phone widths.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=sweden_shots


	const SEED := 2367
	const FULL := ["ASV", "SUP"]

	var league: LeagueHost = null

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		league = scene.menus.league
		var season := LeagueSeason.create("Sweden Evidence", "generated", "fixture_days", SEED,
			FULL, true, ["Sweden"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s label=%s" % [
			str(season.save.competition_ids()), str(season.state().get("season_label", ""))])
		await _shot("sweden_hub", 4)
		await _tables(screen, season)
		await _rules(screen, season)
		await _cups(screen, season)
		await _europe(screen, season)
		await _transfers(screen, season)
		_finish(season)
		await _podium(screen, season)
		await _wiki(WikiModel.LEAGUE, "ASV", "LEAGUE TABLE", "sweden_wiki_asv")
		await _wiki(WikiModel.LEAGUE, "SUP", "LEAGUE TABLE", "sweden_wiki_sup")
		await _wiki(WikiModel.TEAM, "SWE-AIK1", "REGISTRATION", "sweden_wiki_team")
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _wizard() -> void:
		var host: LeagueHost = scene.menus.league
		host.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = host.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Sweden":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Sweden", "SUP")
		LeagueWizardActions.open_floor(screen, "Sweden")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Sweden":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("sweden_wizard", 4)
		await _touch(true)
		await _shot("sweden_phone_wizard", 4)
		await _touch(false)
		host.close()
		await _frames(3)

	func _prepare(season: LeagueSeason) -> void:
		for cid in FULL:
			_mark_where(cid, "matchday <= 8")
		season.record.standings.recompute()

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' ORDER BY id;",
				[competition_id]):
			_mark_played(row)

	func _mark_played(row: Dictionary) -> void:
		var id := str(row["id"])
		var key := abs(hash(id + str(row.get("home_club_id", ""))))
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])

	func _tables(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("table")
		await _frames(3)
		for pair in [["ASV", "sweden_table_asv"], ["SUP", "sweden_table_sup"]]:
			screen.click("tbl:league:%s" % pair[0])
			await _frames(3)
			_print_table(screen, season, str(pair[0]))
			await _shot(str(pair[1]), 4)
		await _touch(true)
		for pair in [["ASV", "sweden_phone_table_asv"], ["SUP", "sweden_phone_table_sup"]]:
			screen.click("tbl:league:%s" % pair[0])
			await _frames(3)
			_print_table(screen, season, str(pair[0]))
			await _shot(str(pair[1]), 4)
		await _touch(false)

	func _rules(screen: LeagueScreen, season: LeagueSeason) -> void:
		var shots := {"ASV": "sweden_rules_asv", "SUP": "sweden_rules_sup"}
		if str(screen.mode) != LeagueScreen.MODE_TABLE:
			screen.click("table")
			await _frames(3)
		for cid in ["ASV", "SUP"]:
			screen.click("tbl:league:%s" % cid)
			await _frames(3)
			screen.click("rules:open")
			await _frames(3)
			_print_rules(screen, cid)
			await _shot(str(shots[cid]), 4)
			if cid == "SUP":
				await _touch(true)
				await _shot("sweden_phone_rules_sup", 4)
				await _touch(false)
			screen.click("rules:reset")
			await _frames(2)
			await _back(screen, 1)

	func _cups(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:cups")
		await _frames(4)
		_print_cups(season)
		await _shot("sweden_cups", 4)
		screen.click("cup:SVC")
		await _frames(4)
		screen.click("cupround:SVC:F")
		await _frames(3)
		await _shot("sweden_cup_final", 4)
		await _touch(true)
		await _shot("sweden_phone_cup", 4)
		await _touch(false)
		await _back(screen, 2)

	func _europe(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:europe")
		await _frames(4)
		var described: Dictionary = CompetitionProjectionRules.describe(season, "ASV")
		print("EUROPE source_notes=%s" % str(
			(described.get("continental", {}) as Dictionary).get("notes", [])))
		await _shot("sweden_europe", 4)
		await _back(screen, 1)

	func _transfers(screen: LeagueScreen, season: LeagueSeason) -> void:
		season.save.set_date("2026-07-10")
		screen.refresh()
		await _frames(3)
		screen.click("nav:transfers")
		await _frames(4)
		var hub := LeagueMarketView.hub(screen)
		print("WINDOWS day=%s SWE=%s" % [str(hub.get("date", "")),
			str(CupHosting.venue_for("SVC", "F"))])
		for raw in hub.get("windows", []):
			var row: Dictionary = raw
			if str(row.get("country", "")) == "SWE":
				print("WINDOW SWE %s" % str(row))
		await _shot("sweden_transfers", 4)
		await _back(screen, 1)

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id FROM league_fixture "
				+ "WHERE status <> 'played' ORDER BY id;"):
			var id := str(row["id"])
			var key := abs(hash(id + str(row.get("home_club_id", ""))))
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()

	func _podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		league.show_season(season, true)
		await _frames(8)
		var summary := season.summary()
		var brackets: Dictionary = summary.get("playoffs", {})
		print("PODIUM status=%s mode=%s brackets=%s max_scroll=%.0f" % [
			str(season.state().get("status", "")), str(screen.mode),
			str(brackets.keys()), screen.body.max_scroll()])
		await _shot("sweden_podium", 6)
		await _scroll_to_needle(screen, "PRELIMINARY ROUND", 0)
		await _shot("sweden_podium_playoff", 6)
		await _touch(true)
		await _scroll_to_needle(screen, "PRELIMINARY ROUND", 0)
		await _shot("sweden_phone_podium", 6)
		await _touch(false)

	func _scroll_to_needle(screen: LeagueScreen, needle: String, index: int) -> bool:
		var matches: Array = []
		if screen.body.content_layer != null:
			_labels_under(screen.body.content_layer, needle, matches)
		if matches.is_empty():
			print("SCROLL skip %s (no label)" % needle)
			return false
		var node: Node = matches[clampi(index, 0, matches.size() - 1)]
		var y := _offset_y(node, screen.body.content_layer)
		screen.body.scroll_to(maxf(y - LeagueChrome.HEADER - 40.0, 0.0))
		await _frames(3)
		return true

	func _labels_under(node: Node, needle: String, out: Array) -> void:
		if node is Label and str((node as Label).text).contains(needle):
			out.append(node)
		for child in node.get_children():
			_labels_under(child, needle, out)

	func _offset_y(node: Node, root: Node) -> float:
		var y := 0.0
		var current := node
		while current != null and current != root:
			if current is Control:
				y += (current as Control).position.y
			current = current.get_parent()
		return y

	func _wiki(page: String, page_id: String, needle: String, shot_name: String) -> void:
		scene.wiki_host.open_page_over_league(page, page_id)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.touch = screen.touch
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != needle:
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 60.0, 0.0))
				break
		await _frames(3)
		await _shot(shot_name, 4)
		scene.wiki_host.close()
		await _frames(2)

	func _touch(on: bool) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = on
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0) if on else 0.0
		scene._sync_overlay_scale()
		await _frames(2)
		var host: LeagueHost = scene.menus.league
		if host.screen != null and host.screen.is_open():
			host.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			host.screen.refresh()
		await _frames(2)

	func _back(screen: LeagueScreen, times: int) -> void:
		for _i in range(times):
			screen.click("back")
			LeagueBusy.tick(screen)
			await _frames(2)

	func _short_name(competition_id: String) -> String:
		return str(PLDatabase.row(
			"SELECT short_name FROM competition WHERE id = ?;", [competition_id])
			.get("short_name", ""))

	func _print_table(screen: LeagueScreen, season: LeagueSeason, competition_id: String) -> void:
		var rules := season.save.rules_for(competition_id)
		var bands := LeagueTableChrome.bands_for(rules, competition_id)
		print("TABLE tab=%s bands=%s labels=%s switcher=%s" % [
			str(screen.sheets.book.table.league_tab), str(bands),
			str(LeagueTableChrome.labels_for(bands, true, competition_id)),
			LeagueCompetitionLabels.competition_code(
				{"id": competition_id, "short_name": _short_name(competition_id)})])

	func _print_rules(screen: LeagueScreen, target: String) -> void:
		var described: Dictionary = CompetitionProjectionRules.describe(screen.season, target)
		print("RULES target=%s/%s chain=%s notes=%s" % [
			str(screen.state.rules.get("target", "")), target,
			str(described.get("tiebreakers", [])), str(described.get("special", []))])

	func _print_cups(season: LeagueSeason) -> void:
		var cups := LeagueCupActive.ids(season.save)
		print("CUPS %s" % str(cups))
		for cup in cups:
			var stages: Array = []
			for row in LeagueCup.rounds(str(cup)):
				stages.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s" % [str(cup), ", ".join(PackedStringArray(stages))])


class israel_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #2570: Israel in the New League cascade, the
	## locked IPL 6/8 and IL2 8/8 split tables, Israeli rules notes, the State
	## Cup and Super Cup pages, Europe, podium and encyclopedia at desktop and
	## phone widths.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=israel_shots


	const SEED := 2570
	const FULL := ["IPL", "IL2"]

	var league: LeagueHost = null

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		league = scene.menus.league
		var season := LeagueSeason.create("Israel Evidence", "generated", "fixture_days", SEED,
			FULL, true, ["Israel"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_prepare(season)
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s label=%s" % [
			str(season.save.competition_ids()), str(season.state().get("season_label", ""))])
		await _shot("israel_hub", 4)
		await _tables(screen, season)
		await _rules(screen, season)
		await _cups(screen, season)
		await _europe(screen, season)
		_finish(season)
		await _podium(screen, season)
		await _wiki(WikiModel.LEAGUE, "IPL", "LEAGUE TABLE", "israel_wiki_ipl")
		await _wiki(WikiModel.LEAGUE, "IL2", "LEAGUE TABLE", "israel_wiki_il2")
		var club := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'IPL' AND stub = 0 ORDER BY id LIMIT 1;")
			.get("id", ""))
		await _wiki(WikiModel.TEAM, club, "REGISTRATION", "israel_wiki_team")
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _wizard() -> void:
		var host: LeagueHost = scene.menus.league
		host.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = host.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Israel":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Israel", "IL2")
		LeagueWizardActions.open_floor(screen, "Israel")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Israel":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("israel_wizard", 4)
		await _touch(true)
		await _shot("israel_phone_wizard", 4)
		await _touch(false)
		host.close()
		await _frames(3)

	func _prepare(season: LeagueSeason) -> void:
		_mark_where("IPL", "matchday <= 26")
		_mark_where("IL2", "matchday <= 30")
		season.record.standings.recompute()
		var ipl := IsraeliSplit.maybe_apply(season, "IPL")
		var il2 := IsraeliSplit.maybe_apply(season, "IL2")
		season.record.standings.recompute()
		season.save.reload()
		print("LOCK ipl=%s il2=%s" % [str(ipl), str(il2)])

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' ORDER BY id;",
				[competition_id]):
			_mark_played(row)

	func _mark_played(row: Dictionary) -> void:
		var id := str(row["id"])
		var key := abs(hash(id + str(row.get("home_club_id", ""))))
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])

	func _tables(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("table")
		await _frames(3)
		for pair in [["IPL", "israel_table_ipl"], ["IL2", "israel_table_il2"]]:
			screen.click("tbl:league:%s" % pair[0])
			await _frames(3)
			_print_table(screen, season, str(pair[0]))
			await _shot(str(pair[1]), 4)
		await _touch(true)
		for pair in [["IPL", "israel_phone_table_ipl"], ["IL2", "israel_phone_table_il2"]]:
			screen.click("tbl:league:%s" % pair[0])
			await _frames(3)
			_print_table(screen, season, str(pair[0]))
			await _shot(str(pair[1]), 4)
		await _touch(false)

	func _rules(screen: LeagueScreen, season: LeagueSeason) -> void:
		var shots := {"IPL": "israel_rules_ipl", "IL2": "israel_rules_il2"}
		if str(screen.mode) != LeagueScreen.MODE_TABLE:
			screen.click("table")
			await _frames(3)
		for cid in ["IPL", "IL2"]:
			screen.click("tbl:league:%s" % cid)
			await _frames(3)
			screen.click("rules:open")
			await _frames(3)
			_print_rules(screen, cid)
			await _shot(str(shots[cid]), 4)
			if cid == "IL2":
				await _touch(true)
				await _shot("israel_phone_rules_il2", 4)
				await _touch(false)
			screen.click("rules:reset")
			await _frames(2)
			await _back(screen, 1)

	func _cups(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:cups")
		await _frames(4)
		_print_cups(season)
		await _shot("israel_cups", 4)
		screen.click("cup:ISC")
		await _frames(4)
		screen.click("cupround:ISC:F")
		await _frames(3)
		await _shot("israel_cup_final", 4)
		await _touch(true)
		await _shot("israel_phone_cup", 4)
		await _touch(false)
		await _back(screen, 2)
		screen.click("nav:cups")
		await _frames(3)
		screen.click("cup:ISSC")
		await _frames(4)
		screen.click("cupround:ISSC:F")
		await _frames(3)
		await _shot("israel_super_cup", 4)
		await _back(screen, 2)

	func _europe(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:europe")
		await _frames(4)
		print("EUROPE cards=%d" % (LeagueEuropeView.hub(screen).get("cards", []) as Array).size())
		await _shot("israel_europe", 4)
		await _back(screen, 1)

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id FROM league_fixture "
				+ "WHERE status <> 'played' ORDER BY id;"):
			var id := str(row["id"])
			var key := abs(hash(id + str(row.get("home_club_id", ""))))
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, id])
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()

	func _podium(screen: LeagueScreen, season: LeagueSeason) -> void:
		league.show_season(season, true)
		await _frames(8)
		print("PODIUM status=%s mode=%s max_scroll=%.0f" % [
			str(season.state().get("status", "")), str(screen.mode), screen.body.max_scroll()])
		await _shot("israel_podium", 6)
		await _touch(true)
		await _shot("israel_phone_podium", 6)
		await _touch(false)

	func _wiki(page: String, page_id: String, needle: String, shot_name: String) -> void:
		scene.wiki_host.open_page_over_league(page, page_id)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.touch = screen.touch
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != needle:
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 60.0, 0.0))
				break
		await _frames(3)
		await _shot(shot_name, 4)
		scene.wiki_host.close()
		await _frames(2)

	func _touch(on: bool) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = on
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0) if on else 0.0
		scene._sync_overlay_scale()
		await _frames(2)
		var host: LeagueHost = scene.menus.league
		if host.screen != null and host.screen.search != null:
			host.screen.search.touch = on
			host.screen.search.state.expanded = not on
			if host.screen.search.frame != null:
				host.screen.search.frame.touch = on
		if host.screen != null and host.screen.is_open():
			host.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			host.screen.refresh()
		await _frames(2)

	func _back(screen: LeagueScreen, times: int) -> void:
		for _i in range(times):
			screen.click("back")
			LeagueBusy.tick(screen)
			await _frames(2)

	func _short_name(competition_id: String) -> String:
		return str(PLDatabase.row(
			"SELECT short_name FROM competition WHERE id = ?;", [competition_id])
			.get("short_name", ""))

	func _print_table(screen: LeagueScreen, season: LeagueSeason, competition_id: String) -> void:
		var rules := season.save.rules_for(competition_id)
		var bands := LeagueTableChrome.bands_for(rules, competition_id)
		print("TABLE tab=%s bands=%s labels=%s switcher=%s" % [
			str(screen.sheets.book.table.league_tab), str(bands),
			str(LeagueTableChrome.labels_for(bands, true, competition_id)),
			LeagueCompetitionLabels.competition_code(
				{"id": competition_id, "short_name": _short_name(competition_id)})])

	func _print_rules(screen: LeagueScreen, target: String) -> void:
		var described: Dictionary = CompetitionProjectionRules.describe(screen.season, target)
		print("RULES target=%s/%s chain=%s notes=%s" % [
			str(screen.state.rules.get("target", "")), target,
			str(described.get("tiebreakers", [])), str(described.get("special", []))])

	func _print_cups(season: LeagueSeason) -> void:
		var cups := LeagueCupActive.ids(season.save)
		print("CUPS %s" % str(cups))
		for cup in cups:
			var stages: Array = []
			for row in LeagueCup.rounds(str(cup)):
				stages.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s" % [str(cup), ", ".join(PackedStringArray(stages))])
