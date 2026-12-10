extends RefCounted

## wiki shot scenarios: the former per-theme drivers, one inner class
## each. `run.gd --theme <id>` instantiates `<id>` and awaits `_initialize`.


class date_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #99: one date form (`15/AUG/2026`) everywhere, with
	## the weekday revealed on hover (or on a held press, on touch).
	##
	## Boots the real game scene, builds a generated season, walks the surfaces that
	## show a date, rests the pointer on that date and writes a PNG into `res://shots/`.
	## Run it with a display (not `--headless`: a headless run has no frame to read).
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=date_shots


	var league = null


	func _initialize() -> void:
		boot()
		await _frames(5)
		league = scene.menus.league
		var season := LeagueSeason.create("Date Evidence", "generated", "fixture_days", 99)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var guard := 0
		while season.record.fixtures.completed_matchdays() < 8 and guard < 20:
			season.advance()
			guard += 1
		league.show_season(season)
		league.screen.mouse = Vector2(-1000.0, -1000.0)
		await _capture_draw("issue99_hub_plain")
		await _hover_shot("issue99_hub_hover", league.screen, true)
		league.screen.click("table")
		await _hover_shot("issue99_table_hover", league.screen, true)
		league.screen.click("back")
		LeagueBusy.tick(league.screen)
		league.open_load()
		await _hover_shot("issue99_load_hover", league.screen)
		league.close()
		league.show_season(season)
		league.screen.click("continue")
		await _hover_shot("issue99_roundup_hover", league.screen, true)
		if league.screen.mode == LeagueScreen.MODE_REPORT:
			var first := ""
			for report in league.screen.state.roundup:
				first = str(report["fixture"]["id"])
				break
			if first != "":
				league.screen.pages.show_report(first)
				await _hover_shot("issue99_report_hover", league.screen)
		# Touch arm: a phone has no hover, so a held press reveals the same weekday.
		league.show_season(season)
		league.screen.touch = true
		league.screen.holding = true
		await _hover_shot("issue99_hub_touch_hold", league.screen, true)
		league.screen.touch = false
		league.screen.holding = false
		# Phone design space: the same hub in the overlay scale a handset uses.
		league.screen.ui_scale = 2.19
		league.screen.refresh()
		await _hover_shot("issue99_hub_phone_hover", league.screen, true)
		league.screen.ui_scale = 1.0
		league.screen.refresh()
		# Encyclopedia surfaces: the snapshot date in the header, then the results
		# table below the fold, whose date cells read in the same form.
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, "")
		await _frames(4)
		await _hover_shot("issue99_wiki_snapshot_hover", scene.wiki_host.screen, true)
		scene.wiki_host.screen.body.scroll_to(2000.0)
		await _frames(4)
		await _capture_draw("issue99_wiki_results")
		print("EXIT done")
		quit()

	## Rest the pointer on a date strip the sheet painted, then capture. The chrome's
	## dates are screen-space; a sheet's rows are read through the body's scroll.
	func _hover_shot(name: String, screen, chrome_only: bool = false) -> void:
		await _frames(3)
		var sources: Array = [screen.hints]
		if not chrome_only and screen.rows_hints != null:
			sources = [screen.rows_hints, screen.hints]
		for source in sources:
			var chrome: bool = source == screen.hints
			for zone in (source as DateHints).zones:
				var rect: Rect2 = zone["rect"]
				var point := _screen_point(screen, rect, chrome)
				if not chrome and not _window(screen).has_point(point):
					# The row is scrolled out of the window: bring it into view.
					screen.body.scroll_to(maxf(0.0, rect.get_center().y - screen.body.size.y * 0.5))
					await _frames(3)
					point = _screen_point(screen, rect, false)
				if not chrome and not _window(screen).has_point(point):
					continue
				screen.mouse = point
				await _frames(4)
				var zone_date := str(zone["date"])
				print("HOVER %s date=%s weekday=%s at=%s" % [name, zone_date,
					FixtureCalendar.weekday_label(zone_date), str(point)])
				await _capture_draw(name)
				return
		print("SHOT %s has no date strip in view" % name)

	func _window(screen) -> Rect2:
		if screen.body == null:
			return Rect2(Vector2.ZERO, Vector2(4000.0, 4000.0))
		return Rect2(screen.body.position, screen.body.size)

	## A strip in screen units. The chrome paints in screen space; a body's rows are
	## either body-local (the encyclopedia) or design space (the league sheets).
	func _screen_point(screen, rect: Rect2, chrome: bool) -> Vector2:
		var c := rect.get_center()
		if chrome or screen.body == null:
			return c
		if bool(screen.tooltip.rows_local):
			return c + screen.body.position - Vector2(0.0, screen.body.scroll)
		return c - Vector2(screen.body.hscroll, screen.body.scroll)

class club_name_shots extends "res://tools/shots/scenario.gd":

	## Desktop evidence for the full club name on every table surface (#407).
	##
	## Boots the real game scene on a 1600x900 sheet, builds a generated season so
	## the tables carry a live record, and shoots the four catalogue screens this
	## change touches: the league table (compact and full), the calendar, the hub
	## and the encyclopedia's league page.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=club_name_shots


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
			league.screen.sheets.book.table.mode = LeagueTableView.COMPACT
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
		league.screen.sheets.book.table.mode = LeagueTableView.FULL
		league.screen.refresh()
		await _shot("issue407_table_full", 5)
		league.screen.sheets.book.table.mode = LeagueTableView.COMPACT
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

class interest_board_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the Teams of Interest sheet as a Control tree (#514).
	##
	## Boots the real game scene, builds a generated season, follows a club, types a
	## search, and writes the poses the sheet shows: the desktop form, the search
	## holding focus with its caret, and the same sheet at handheld scale. Prints
	## each pose's strip geometry so the evidence page carries numbers too.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=interest_board_shots


	const SEED := 2030
	const CLUB := "ENG-MUN1"
	const QUERY := "man"


	var league: LeagueHost = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		league = scene.menus.league
		var season := LeagueSeason.create("Interest Board", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		season.advance()
		season.advance()
		league.show_season(season)
		season.set_interest(CLUB, true)
		league.screen.refresh()
		await _shot("ui514_interest_hub", 4)
		LeaguePanelDoors.nav(league.screen, "interest")
		league.screen.state.interest_query = QUERY
		league.screen.refresh()
		await _shot("ui514_interest_desk", 4)
		_print_strip("desk")
		league.screen.focus.take(LeagueFieldFocus.INTEREST,
			LeagueFieldFocus.field_rect(league.screen, LeagueFieldFocus.INTEREST),
			QUERY, float(league.screen.ui_scale))
		league.screen.refresh()
		await _shot("ui514_interest_desk_focus", 4)
		league.screen.focus.blur()
		league.screen.refresh()
		await _phone()
		await _shot("ui514_interest_phone", 4)
		_print_strip("phone")
		await _desktop()
		print("EXIT season=", season.save.slug, " interests=", season.record.interest.interests())
		quit()

	func _desktop() -> void:
		scene.dev.ui_scale = 0.0
		scene._sync_overlay_scale()
		await _frames(2)
		if league.screen.mode == LeagueScreen.MODE_INTEREST:
			league.screen.refresh()

	func _phone() -> void:
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
		scene._sync_overlay_scale()
		await _frames(2)
		if league.screen.mode == LeagueScreen.MODE_INTEREST:
			league.screen.refresh()
		await _frames(2)

	func _print_strip(label: String) -> void:
		var strip: InterestBoard = league.screen.sheets.interest.strip
		var shown := 0
		for node in strip._results:
			if (node as Control).visible:
				shown += 1
		print("STRIP ", label, " query=", league.screen.state.interest_query,
			" size=", strip.size, " results=", shown,
			" clubs=", strip._clubs.size(), " removes=", strip._removes.size(),
			" field=", strip._field.get_rect(), " caret=", strip._caret.visible)

class interest_long_press_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the long-press menu (#107).
	##
	## Boots the real game scene, builds a generated season, holds a club name on the
	## hub, and writes the poses the gesture shows: the menu over the hub, the same
	## name gold once the door followed it, and the menu over the broadcast overlay.
	## Run it on a display — a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=interest_long_press_shots


	const SEED := 2032


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Long Press Season", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		season.advance()
		league.show_season(season)
		# The day the plan is on, so the first rows carry club names.
		season.save.set_date(season.record.fixtures.all(2)[0]["kickoff"])
		season.save.set_matchday(2)
		league.screen.refresh()
		await _frames(3)
		var screen: LeagueScreen = league.screen
		var zone := _name(screen)
		if zone.is_empty():
			print("EXIT the hub painted no club name")
			quit()
			return
		var club := str(zone["club_id"])
		var at: Vector2 = (zone["rect"] as Rect2).get_center()
		# What a held finger does: the press, then the clock, then the menu on top.
		screen.interest.press_at(at)
		screen.interest.tick(InterestPress.HOLD + 0.01)
		await _shot("long_press_hub", 4)
		# The door follows the club, and the sheet repaints with its names gold.
		var vp: Vector2 = screen.design_vp()
		screen.click(screen.interest.menu.hit(screen.interest.menu.door_rect(vp).get_center(), vp))
		await _shot("long_press_followed", 4)
		# The same hold over the broadcast overlay's scoreboard.
		scene.menus.league.close()
		scene._on_fixture_confirmed(club, _other(club))
		_kick_briefing()
		scene.paused = true
		scene.hud.queue_redraw()
		await _frames(4)
		var door := _hud_door(scene, "team_0")
		if door.size.x > 0.0:
			var hud_at: Vector2 = door.get_center()
			scene.hud.interest.press_at(hud_at)
			scene.hud.interest.tick(InterestPress.HOLD + 0.01)
			await _shot("long_press_hud", 4)
		print("EXIT season=", season.save.slug, " interests=", season.record.interest.interests(),
			" club=", club)
		quit()

	## The first club name the hub painted, in design space.
	func _name(screen: LeagueScreen) -> Dictionary:
		if screen.rows_names == null:
			return {}
		for zone in screen.rows_names.zones:
			return zone
		return {}

	func _other(club: String) -> String:
		for id in TeamData.team_ids():
			if str(id) != club:
				return str(id)
		return "ENG-MCI1"

	func _hud_door(game, id: String) -> Rect2:
		for b in game.hud.buttons:
			if str(b["id"]) == id:
				return b["rect"]
		return Rect2()

	## Every watched match now opens the pre-match briefing first (#157): kick it off
	## so the pose this tool captures is the match, not the briefing.
	func _kick_briefing() -> void:
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")

class wiki_control_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #514: the encyclopedia is a Control tree now.
	##
	## Opens the real encyclopedia over a season and shoots the league table and a
	## club page at the desktop sheet (1600 x 900) and the phone design space
	## (1096 x 493). Writes a PNG per pose into `res://shots/`.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=wiki_control_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		await _design(Vector2(1600.0, 900.0), false)
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(4)
		await _shot("issue514_wiki_league_1600")
		scene.wiki_host.screen.open(WikiModel.TEAM, "ENG-MUN1")
		await _frames(4)
		await _shot("issue514_wiki_club_1600")
		await _design(Vector2(1096.0, 493.0), true)
		scene.wiki_host.screen.open(WikiModel.LEAGUE, "")
		await _frames(4)
		await _shot("issue514_wiki_league_phone")
		print("EXIT done")
		quit()

	func _design(vp: Vector2, touch: bool) -> void:
		root.size = Vector2i(roundi(vp.x), roundi(vp.y))
		await _frames(3)
		scene.dev.ui_scale = 0.0
		scene.hud_scale = 1.0
		scene.chrome_scale = 1.0
		scene.touch = touch
		scene.menus.sync(Transform2D.IDENTITY, 1.0, scene.touch)
		if scene.wiki_host != null:
			scene.wiki_host.screen.touch = scene.touch
			scene.wiki_host.sync_scale()
		await _frames(3)

class wiki_footer_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #203: the encyclopedia's footer names only gestures
	## the surface in front of the player can take.
	##
	## Boots the real game scene at the design space a 2400x1080 handset uses, opens
	## the encyclopedia over a league season, and shoots:
	##
	##   * the league table on the phone: touch copy, no keys in it,
	##   * the top of a club page, where the rows on screen are values, not links,
	##   * the same club page scrolled onto its squad, where rows open players,
	##   * the desktop sheet for the same pages, which keeps its keys.
	##
	## Writes a PNG per pose into `res://shots/` and prints the geometry it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=wiki_footer_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Footer Evidence", "generated", "fixture_days", 203)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		scene.menus.league.show_season(season)
		# A 2400x1080 handset at 420 dpi reads a 1096x493 design space.
		await _design(Vector2(1096.0, 493.0), true)
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, "")
		await _frames(4)
		_report("phone league table", scene.wiki_host.screen)
		await _shot("issue203_phone_league")
		# A club page: its first screen is the record and the tactical profile.
		scene.wiki_host.screen.open(WikiModel.TEAM, "ENG-MUN1")
		await _frames(4)
		scene.wiki_host.screen.body.scroll_to(0.0)
		await _frames(3)
		_report("phone club page top", scene.wiki_host.screen)
		await _shot("issue203_phone_club_top")
		# The squad below it carries the player links.
		scene.wiki_host.screen.body.scroll_to(520.0)
		await _frames(4)
		_report("phone club page squad", scene.wiki_host.screen)
		await _shot("issue203_phone_club_squad")
		# The same pages on a desktop window, which has a keyboard to name.
		await _design(Vector2(1600.0, 900.0), false)
		scene.wiki_host.screen.open(WikiModel.LEAGUE, "")
		await _frames(4)
		_report("desktop league table", scene.wiki_host.screen)
		await _shot("issue203_desktop_league")
		scene.wiki_host.screen.open(WikiModel.TEAM, "ENG-MUN1")
		await _frames(4)
		_report("desktop club page top", scene.wiki_host.screen)
		await _shot("issue203_desktop_club_top")
		print("EXIT done")
		quit()

	## Put the chrome layer in a design space: the wiki reads `ui_scale` against the
	## window, so the layer scale is the window divided by the design width.
	func _design(vp: Vector2, touch: bool) -> void:
		var scale: float = scene.get_viewport().get_visible_rect().size.x / vp.x
		scene.dev.ui_scale = scale
		scene._sync_overlay_scale()
		scene.touch = touch
		if scene.wiki_host != null:
			scene.wiki_host.screen.touch = touch
			scene.wiki_host.sync_scale()
		await _frames(4)
		print("DESIGN %s scale %.3f touch %s -> %s" % [str(vp), scale, str(touch), str(scene.wiki_host.screen.design_vp())])

	## What the footer would say, from the same three facts the paint reads.
	func _report(label: String, screen) -> void:
		var can_open: bool = screen.body != null and screen.body.has_open_row_in_view()
		var can_scroll: bool = screen.body != null and screen.body.max_scroll() > 0.0
		print("FOOTER %s touch=%s open=%s scroll=%s text=%s" % [
			label, str(screen.touch), str(can_open), str(can_scroll),
			WikiChrome.footer_hint(bool(screen.touch), can_open, can_scroll)])

class wiki_phone_table_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #370: a phone's encyclopedia league page opens on the
	## table instead of one club.
	##
	## Shoots the league page at the handset design space (411 dp, the phone's own
	## 1 design unit = 1 dp), at the narrower 360 dp pose, and at the desktop sheet
	## (1600 × 900), so the dense reading is checked as well as the phone one.
	## Writes a PNG per pose into `res://shots/`.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=wiki_phone_table_shots


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		await _pose(Vector2(914.0, 411.0), "issue370_league_411")
		await _pose(Vector2(640.0, 360.0), "issue370_league_360")
		await _pose(Vector2(1600.0, 900.0), "issue370_league_1600")
		print("EXIT done")
		quit()

	func _pose(vp: Vector2, name: String) -> void:
		root.size = Vector2i(roundi(vp.x), roundi(vp.y))
		await _frames(3)
		scene.dev.ui_scale = 0.0
		scene.hud_scale = 1.0
		scene.chrome_scale = 1.0
		scene.touch = vp.y < 620.0
		scene.menus.sync(Transform2D.IDENTITY, 1.0, scene.touch)
		if scene.wiki_host == null:
			return
		scene.wiki_host.screen.touch = scene.touch
		scene.wiki_host.sync_scale()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(4)
		var screen = scene.wiki_host.screen
		var shown := 0
		for row in screen.body.rows():
			var r: Rect2 = row["rect"]
			if str(row["k"]) == "trow" and r.position.y >= 0.0 and r.end.y <= screen.body.size.y:
				shown += 1
		print("POSE %s design=%s header=%.1f body=%.1f club_rows=%d strip=%d" % [
			name, str(screen.design_vp()), screen.body.position.y, screen.body.size.y, shown,
			screen.strip.rects.size()])
		await _shot(name)
		scene.wiki_host.close()
		await _frames(2)

class calendar_chips_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the calendar's weekday row over the filter chips (#901).
	##
	## Boots the real game, opens a generated season that runs the three European
	## cups, opens the calendar and prints the chip row against every weekday
	## letter before saving the frame. Run once per window size under review:
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=calendar_chips_shots
	##   godot --path . --resolution 2560x1440 --script res://tools/shots/run.gd -- --theme=calendar_chips_shots


	const SEED := 9010


	var league: LeagueHost = null

	var screen: LeagueScreen = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		league = scene.menus.league
		var season := LeagueSeason.create("Calendar Chips Evidence", "generated", "fixture_days",
			SEED, ["PL"], true, [], true)
		if season == null:
			print("SKIP no season")
			quit()
			return
		league.show_season(season)
		await _frames(3)
		LeagueDoors.open_calendar(league.screen)
		await _frames(4)
		screen = league.screen
		_report()
		await _shot_named("calendar_chips", func(img: Image) -> String: return "%s_%dx%d" % ["calendar_chips", img.get_width(), img.get_height()], 4)
		league.close()
		await _frames(2)
		print("EXIT")
		quit()

	func _report() -> void:
		var vp: Vector2 = screen.design_vp()
		var view: Dictionary = LeagueView.build(screen)
		var board := screen.sheets.book.calendar.board
		var cells: Array = board._cells
		var first := Rect2()
		if not cells.is_empty():
			var panel := (cells[0] as Dictionary)["panel"] as Panel
			first = Rect2(panel.global_position, panel.size)
		print("POSE vp=%s touch=%s month=%s filters=%d first_cell=%s" % [str(vp),
			str(screen.touch), str(view.get("month", "")),
			(view.get("filters", []) as Array).size(), str(first)])
		for chip in LeagueCalendarView.chip_rects(vp, view):
			print("CHIP %s %s" % [str(chip["label"]), str(chip["rect"])])
		for i in range(7):
			var label := board._weekdays[i] as Label
			print("WEEKDAY %s ink=%s baseline=%.1f" % [label.text,
				str(Rect2(label.global_position, label.size)), label.position.y + label.size.y * 0.5])

class calendar_legend_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the calendar's day-counter legend (#382).
	##
	## Boots the real game scene, opens a generated season on its calendar and
	## shoots the sheet at the desktop size and at the two handset sizes, printing
	## the month label, the legend and the month doors so the geometry can be
	## checked against the pixels. Writes `res://shots/calendar_legend_<pose>.png`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=calendar_legend_shots


	const SEED := 3820


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Calendar Legend Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("SKIP no season")
			quit()
			return
		league.show_season(season)
		await _frames(3)
		LeagueDoors.open_calendar(league.screen)
		await _frames(3)
		await _desktop(league.screen)
		await _phone(league.screen)
		await _short(league.screen)
		league.close()
		await _frames(2)
		print("EXIT")
		quit()

	func _desktop(screen) -> void:
		await _scale(0.0)
		await _report("desktop_1600", screen)
		await _shot("calendar_legend_1600", 4)

	func _phone(screen) -> void:
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _report("phone_411", screen)
		await _shot("calendar_legend_411", 4)

	func _short(screen) -> void:
		await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 360.0, 1.0))
		await _report("phone_360", screen)
		await _shot("calendar_legend_360", 4)

	func _scale(ui_scale: float) -> void:
		scene.dev.ui_scale = ui_scale
		scene._sync_overlay_scale()
		await _frames(3)
		var screen = scene.menus.league.screen
		if screen != null and screen.is_open():
			screen.refresh()
			await _frames(3)

	func _report(name: String, screen) -> void:
		var vp: Vector2 = screen.design_vp()
		var view: Dictionary = LeagueView.build(screen)
		var fonts: Dictionary = UiChrome.fonts()
		var month: String = LeagueMonth.label(str(view.get("month", "")))
		var month_w: float = UiChrome.text_width(fonts["bold"], month, 13)
		var legend: Dictionary = LeagueCalendarView.legend_rect(vp, view, fonts)
		var doors: Array = LeagueCalendarView.month_door_rects(vp, screen.touch)
		print("LEGEND %s vp=%s touch=%s month=%s %.1f..%.1f legend=%s %s doors=%.1f grid=%.1f" % [
			name, str(vp), str(screen.touch), month, 24.0, 24.0 + month_w,
			str(legend.get("text", "(none)")), str(legend.get("rect", Rect2())),
			(doors[0] as Rect2).position.x, LeagueCalendarView.grid_top(screen.touch)])

class calendar_marks_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the calendar's mixed-competition day marks (#1049).
	##
	## Boots the real game, opens a generated Premier League season with the English
	## cups and UEFA on, picks the first day that carries more than one competition
	## and prints every day mark and the month-line legend before saving the frame.
	## Run once per window size under review:
	##
	##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . \
	##     --rendering-driver opengl3 --resolution 1600x900 \
	##     --script res://tools/shots/run.gd -- --theme=calendar_marks_shots


	const SEED := 1049


	var league: LeagueHost = null

	var screen: LeagueScreen = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		league = scene.menus.league
		var season := LeagueSeason.create("Calendar Marks Evidence", "generated", "fixture_days",
			SEED, ["PL"], true, ["England"], true)
		if season == null:
			print("SKIP no season")
			quit()
			return
		league.show_season(season)
		await _frames(3)
		LeagueDoors.open_calendar(league.screen)
		await _frames(4)
		screen = league.screen
		_open_mixed(screen)
		await _frames(4)
		_report()
		await _shot_named("calendar_marks", func(img: Image) -> String: return "%s_%dx%d" % ["calendar_marks", img.get_width(), img.get_height()], 4)
		league.close()
		await _frames(2)
		print("EXIT")
		quit()

	func _open_mixed(s) -> void:
		var keys: Array = s.state.days_cache.keys()
		keys.sort()
		for date in keys:
			var by: Dictionary = (s.state.days_cache[date] as Dictionary).get("by_league", {})
			if by.size() > 1 and not LeagueCalendarBoard._cup_only(by):
				s.state.month = str(date).substr(0, 7)
				LeagueCalendar.pick(s, str(date))
				return
		print("SKIP no mixed day")

	func _report() -> void:
		var vp: Vector2 = screen.design_vp()
		var view: Dictionary = LeagueView.build(screen)
		var fonts: Dictionary = UiChrome.fonts()
		var legend: Dictionary = LeagueCalendarView.legend_rect(vp, view, fonts)
		print("POSE vp=%s touch=%s month=%s day=%s" % [str(vp), str(screen.touch),
			str(view.get("month", "")), str(view.get("day", ""))])
		print("LEGEND %s" % str(legend.get("text", "(none)")))
		var board := screen.sheets.book.calendar.board
		for cell in board._cells:
			if not (cell["panel"] as Panel).visible:
				continue
			var text := ""
			for mark in (cell["marks"] as Array):
				if (mark as Label).visible:
					text += (mark as Label).text + " | "
			var count := cell["count"] as Label
			print("MARK day=%s count=%s marks=%s" % [(cell["day"] as Label).text,
				count.text if count.visible else "-", text.strip_edges()])

class squad_list_shots extends "res://tools/shots/scenario.gd":


	const SEED := 4480042


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		boot()
		await _frames(3)
		scene.menus.close()
		var season := LeagueSeason.create("UEFA List Evidence", "generated", "fixture_days", SEED,
			["PL"], false, [], true)
		if season == null:
			print("EXIT no season")
			quit()
			return
		var club := _english_entrant()
		var seller := _seller()
		_fill_list(club, seller)
		print("LIST %s used=%d/%d" % [club, SquadListEligibility.slots_used(club, "UCL"), SquadList.slots()])
		await _pose(Vector2(1600.0, 900.0), club, "issue448_uefa_list")
		var rider := _extra_adult(seller)
		if rider != "":
			PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, rider])
			SquadList.register(club, "UCL", rider, SquadList.INELIGIBLE, MarketDealRules.LIST)
			print("FORCED %s reads %s" % [rider, SquadList.state_of(rider, "UCL")])
			await _pose(Vector2(1600.0, 900.0), club, "issue448_ineligible")
		await _pose(Vector2(914.0, 411.0), club, "issue448_uefa_list_phone")
		print("EXIT done")
		quit()

	func _pose(vp: Vector2, club: String, shot_name: String) -> void:
		root.size = Vector2i(roundi(vp.x), roundi(vp.y))
		await _frames(3)
		scene.dev.ui_scale = 0.0
		scene.hud_scale = 1.0
		scene.chrome_scale = 1.0
		scene.touch = vp.y < 620.0
		scene.menus.sync(Transform2D.IDENTITY, 1.0, scene.touch)
		if scene.wiki_host == null:
			print("SHOT %s skipped (no wiki host)" % shot_name)
			return
		scene.wiki_host.screen.touch = scene.touch
		scene.wiki_host.sync_scale()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.TEAM, club)
		await _frames(4)
		var screen = scene.wiki_host.screen
		var rows := 0
		var at := -1.0
		for row in screen.body.rows():
			if " LIST  ·  " in str(row.get("text", "")):
				rows += 1
				at = (row["rect"] as Rect2).position.y
		if at >= 0.0:
			screen.body.scroll_to(maxf(at - 24.0, 0.0))
			await _frames(3)
		print("POSE %s list_rows=%d at=%.1f scroll=%.1f" % [shot_name, rows, at,
			screen.body.scroll])
		await _shot(shot_name)
		scene.wiki_host.close()
		await _frames(2)

	func _english_entrant() -> String:
		var rows := PLDatabase.rows(
			"SELECT cm.member_id FROM competition_member cm JOIN club c ON c.id = cm.member_id "
			+ "JOIN player p ON p.club_id = c.id "
			+ "WHERE cm.competition_id = 'UCL' AND cm.member_kind = 'club' AND c.stub = 0 "
			+ "AND c.competition_id = 'PL' GROUP BY cm.member_id "
			+ "ORDER BY COUNT(p.id) DESC, cm.member_id;")
		return str(rows[0]["member_id"]) if not rows.is_empty() else "ENG-MCI1"

	func _seller() -> String:
		var rows := PLDatabase.rows(
			"SELECT c.id FROM club c WHERE c.competition_id = 'PL' AND c.stub = 0 "
			+ "AND NOT EXISTS (SELECT 1 FROM competition_member cm WHERE cm.member_kind = 'club' "
			+ "AND cm.member_id = c.id AND cm.competition_id IN ('UCL', 'UEL', 'UECL')) "
			+ "ORDER BY c.id;")
		return str(rows[0]["id"]) if not rows.is_empty() else "ENG-BRE1"

	func _extra_adult(seller: String) -> String:
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND age >= 21 ORDER BY ovr, id;", [seller]):
			return str(row["id"])
		return ""

	func _fill_list(club: String, seller: String) -> void:
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ? AND age >= 21 ORDER BY id;", [club]):
			SquadList.register(club, "UCL", str(row["id"]), SquadList.REGISTERED)
		var used := SquadListEligibility.slots_used(club, "UCL")
		while used < SquadList.slots():
			var rider := _extra_adult(seller)
			if rider == "":
				return
			PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, rider])
			SquadList.register(club, "UCL", rider, SquadList.REGISTERED)
			used += 1

class squad_quota_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the squad-list quotas (#539): a club over its ceiling
	## reads PROVISIONAL, the projection line names the lapsed exemptions, and the
	## UNLIST repair door is on the provisional club's player page.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=squad_quota_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=squad_quota_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 5391
	const OPEN_DATE := "2026-11-01"
	const WINTER_DATE := "2027-01-15"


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
		boot()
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
			WikiDoors.unlist(scene.wiki_host.screen, player)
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
