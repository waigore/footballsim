extends RefCounted

## match shot scenarios: the former per-theme drivers, one inner class
## each. `run.gd --theme <id>` instantiates `<id>` and awaits `_initialize`.


class attr_view_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the Simplified / Full attribute reading (#411).
	##
	## Opens the encyclopedia player page, the club squad table and an in-match
	## player card, pressing every mode door, then shoots the desktop and the
	## phone-landscape poses. Prints the grid geometry and the door rects beside the
	## pixels so a reviewer can check the reading without counting pixels.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=attr_view_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		Prefs.save_attrs("SIMPLIFIED")
		var host = scene.wiki_host
		host.open_page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
		await _frames(4)
		_report("player_simplified", host.screen)
		await _shot("attrs_player_simplified", 4)

		host.screen.click("attrs:FULL")
		await _frames(4)
		_report("player_full", host.screen)
		await _shot("attrs_player_full", 4)

		host.open_page(WikiModel.TEAM, "ENG-MUN1")
		await _frames(5)
		_report("club_full", host.screen)
		await _shot("attrs_club_full", 4)

		await _phone(host)
		_report("club_full_compact", host.screen)
		await _shot("attrs_club_full_compact", 4)
		await _desktop()

		host.close()
		await _frames(2)
		scene._toggle_mode()
		scene.focus_id = 5
		scene.hud.slide = 1.0
		await _frames(12)
		_report_card("match_full_desktop")
		await _shot("attrs_match_full", 4)

		Prefs.save_attrs("SIMPLIFIED")
		await _frames(4)
		_report_card("match_simple_desktop")
		await _shot("attrs_match_simplified", 4)

		Prefs.save_attrs("SIMPLIFIED")
		scene.paused = true
		scene.hud.set_hud_visible(false, true)
		await _frames(6)
		await _shot("attrs_match_hud_hidden", 4)
		scene.paused = false
		scene.hud.set_hud_visible(true, true)
		await _frames(6)

		Prefs.save_attrs("FULL")
		await _phone(host)
		await _frames(8)
		_report_card("match_full_phone")
		await _shot("attrs_match_full_phone", 4)
		host.open_page(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
		await _frames(6)
		_report("player_full_phone", host.screen)
		await _shot("attrs_player_full_phone", 4)
		host.close()
		await _frames(2)
		await _desktop()
		await _frames(6)
		_report_card("match_full_back_on_desktop")
		Prefs.save_attrs("SIMPLIFIED")
		print("EXIT")
		quit()

	func _phone(host) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene._sync_overlay_scale()
		await _frames(4)
		if host.screen != null and host.screen.sync != null:
			host.screen.sync.refresh()
		await _frames(2)

	func _desktop() -> void:
		scene.dev.ui_scale = 1.0
		scene._sync_overlay_scale()
		await _frames(4)

	func _rows_of(screen) -> Array:
		var out: Array = []
		for row in screen.body._rows:
			var kind := str(row.get("k", ""))
			if kind == "gridrow":
				var groups: Array = row.get("groups", [])
				out.append("grid %d groups/%d cols %.0fx%.0f" % [groups.size(),
					int(row.get("cols", 0)), (row["rect"] as Rect2).size.x,
					(row["rect"] as Rect2).size.y])
			elif kind == "door":
				out.append("door '%s' %s" % [str(row.get("text", "")), str(row["rect"])])
			elif kind == "thead":
				out.append("thead %s" % str(row.get("cols", [])))
		return out

	func _report(name: String, screen) -> void:
		print("ATTRS %s pref=%s vp=%s scroll=%.0f/%s %s" % [name, Prefs.load_attrs(),
			str(screen.design_vp()), screen.body.scroll, str(screen.body.max_scroll()),
			str(_rows_of(screen))])

	func _report_card(name: String) -> void:
		var card = scene.hud.card
		var vp: Vector2 = scene.hud.design_vp()
		var p = card.player(scene.hud.engine, scene.hud.game)
		var cells := 0
		if p != null:
			cells = AttrView.flat(str(p.role), card._subs(p)).size()
		print("CARD %s mode=%s vp=%s rect=%s cells=%d door=%s" % [name, str(card.mode),
			str(vp), str(card.rect_for(vp)), cells, str(card.attrs_rect(vp))])

class goal_clip_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for per-goal report highlights (#89).
	##
	## Boots the real game scene, builds a season, settles a matchday so its reports
	## carry clips, then shoots the report (commentary + ▶), a clip mid-flight and a
	## clip at the goal. Run it on a display — a headless run has no frame to read
	## back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=goal_clip_shots
	##
	## PNGs land in `res://shots/` (gitignored); copy the ones used as evidence into
	## the wiki's `evidence/images/` tree.


	const OUT := "res://shots"


	func _initialize() -> void:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Clip Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		season.advance()
		league.show_season(season)
		var fixture := ""
		for fx in season.record.fixtures.all():
			if season.record.clips.list(str(fx["id"])).size() > 1:
				fixture = str(fx["id"])
				break
		if fixture == "":
			print("EXIT no fixture with clips")
			quit()
			return
		league.screen.pages.show_report(fixture)
		var rows := season.record.clips.list(fixture)
		print("REPORT fixture=", fixture, " goals=", rows.size(), " mode=", league.screen.mode)
		for row in rows:
			print("  goal ", row["goal_index"], " ", row["minute"], "' ", row["scorer_name"],
				" · ", row["commentary"])
		await _capture_draw("report_goals", 1)
		var door := ""
		for item in league.screen.buttons:
			if str(item["id"]).begins_with("goal:"):
				door = str(item["id"])
				break
		if door == "":
			print("EXIT the report offers no play door")
			quit()
			return
		league.screen.click(door)
		print("CLIP started door=", door, " replay=", scene.replay != null,
			" home=", scene.home_id, " away=", scene.away_id)
		await _frames(60)
		await _capture_draw("goal_clip_play", 1)
		# Wait on the state, not a frame count: the shot has to be in the net.
		# Wait on the state, not a frame count: the clip has to reach its shot. A
		# windowed run has no vsync cap, so pace it by the clock and a wall deadline.
		var deadline := Time.get_ticks_msec() + 25000
		while scene.replay != null and int(scene.engine.score[0]) + int(scene.engine.score[1]) == 0 \
				and Time.get_ticks_msec() < deadline:
			await process_frame
		print("CLIP clock=", scene.engine.display_clock(), " score=", scene.engine.score)
		await _capture_draw("goal_clip_goal", 1)
		scene._skip()
		await _frames(6)
		print("DONE back to report mode=", league.screen.mode, " layer=", league.layer.visible)
		quit()

class hud_toggle_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #158: the match HUD hides and shows its chrome with
	## a short slide, keeps the score and the match cards, leaves one discreet door,
	## and remembers the choice; a phone opens in follow.
	##
	## Boots the real game scene and shoots:
	##
	##   * the desktop broadcast with the chrome up (the pill sits above the ticker),
	##   * the same frame with the chrome hidden: scoreboard, pill and pitch only,
	##   * half time with the chrome hidden: the whistle card still reads over it,
	##   * the settings sheet with the MATCH HUD row ON and OFF,
	##   * the phone design space with the chrome up and hidden.
	##
	## Writes a PNG per pose into `res://shots/` and prints the geometry it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=hud_toggle_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		scene.paused = true
		scene.engine.clock = 63.0 * 60.0
		scene.engine.score[0] = 2
		scene.engine.score[1] = 1
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _shot("issue158_desktop_shown", 4)
		_print_pill("desktop shown")
		scene.hud.set_hud_visible(false)
		scene.hud._process(1.0)
		scene.hud.queue_redraw()
		await _shot("issue158_desktop_hidden", 4)
		_print_pill("desktop hidden")
		# Half way through the glide, so the capture shows the bands travelling
		# rather than a cut.
		scene.hud.slide = 0.5
		scene.hud.queue_redraw()
		await _shot("issue158_desktop_midslide", 4)
		scene.hud.slide = 0.0
		scene.hud.queue_redraw()
		# Half time: the whistle card is a match card, so it stays over the pitch
		# while the bands are gone.
		scene.engine.goal_sheet = [
			{"team": 0, "minute": 23, "scorer": "B. Šeško", "own_goal": false},
			{"team": 1, "minute": 41, "scorer": "E. Haaland", "own_goal": false},
			{"team": 0, "minute": 77, "scorer": "B. Šeško", "own_goal": false},
		]
		scene.engine.phase = "half_time"
		scene.hud.queue_redraw()
		await _shot("issue158_desktop_hidden_halftime", 4)
		# The settings sheet reads and writes the same pref as the pill and the key.
		scene.engine.phase = "kickoff"
		scene.hud.set_hud_visible(true)
		scene.menus.open_settings()
		await _shot("issue158_settings_on", 4)
		scene.menus.shell.click(scene.menus.shell.settings.rect_for("hud").get_center())
		await _shot("issue158_settings_off", 4)
		scene.menus.shell.click(scene.menus.shell.settings.rect_for("hud").get_center())
		scene.menus.close()
		scene.hud_layer.visible = true
		# Phone design space: the same two poses at the overlay scale a handset gets.
		scene.dev.ui_scale = 2.2
		scene._sync_overlay_scale()
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _shot("issue158_phone_shown", 4)
		_print_pill("phone shown")
		scene.hud.set_hud_visible(false)
		scene.hud._process(1.0)
		scene.hud.queue_redraw()
		await _shot("issue158_phone_hidden", 4)
		_print_pill("phone hidden")
		# Leave the developer's own prefs as they were: the captures must not decide
		# how the next launch opens.
		scene.hud.set_hud_visible(true)
		print("EXIT camera=", scene.camera.mode, " touch=", scene.touch, " scale=", scene.hud_scale)
		quit()

	func _print_pill(label: String) -> void:
		var vp: Vector2 = scene.hud.design_vp()
		var r: Rect2 = HudLayout.hud_toggle_rect(vp, scene.hud.touch)
		print("%s: design vp=%s pill=%s shown=%s slide=%.2f" % [label, vp, r, scene.hud.hud_visible, scene.hud.slide])

class keeper_stand_in_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the stand-in keeper (#792): the club page's squad row
	## and the pre-match briefing when a club has no fit keeper.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=keeper_stand_in_shots


	const SEED := 7920
	const OUT := "res://shots"


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1600, 900)
		boot()
		await _frames(4)
		scene.menus.close()
		var season := LeagueSeason.create("Stand-in Keeper Evidence", "generated", "fixture_days",
			SEED, ["PL"], false)
		if season == null:
			print("EXIT no season")
			quit()
			return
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
		var club := str(fixture["home_club_id"])
		var date := str(fixture["kickoff"])
		var ruled := 0
		for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? AND role = 'GK';", [club]):
			SeasonAvailability.injure(str(row.get("id", "")), club, date, "knock", 21, 1.0)
			ruled += 1
		PLRepository.shared().invalidate()
		LineupSelection.apply(club)
		PLRepository.shared().invalidate()
		var team := TeamData.get_team(club)
		var nominated: Variant = KeeperNomination.pick(team.get("starters", []))
		print("STANDIN club=%s ruled=%d keeper=%s role=%s" % [club, ruled,
			str((nominated as Dictionary).get("name", "")) if nominated is Dictionary else "",
			str((nominated as Dictionary).get("role", "")) if nominated is Dictionary else ""])
		await _pose_club(club)
		await _pose_briefing(season, fixture)
		print("EXIT done")
		quit()

	func _pose_club(club: String) -> void:
		if scene.wiki_host == null:
			print("SHOT club skipped (no wiki host)")
			return
		scene.dev.ui_scale = 0.0
		scene.hud_scale = 1.0
		scene.chrome_scale = 1.0
		scene.touch = false
		scene.wiki_host.screen.touch = false
		scene.wiki_host.sync_scale()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.TEAM, club)
		await _frames(4)
		var screen = scene.wiki_host.screen
		var at := -1.0
		var rows := 0
		for row in screen.body.rows():
			if str(row.get("text", "")) == "SQUAD":
				at = (row["rect"] as Rect2).position.y
				rows += 1
		if at >= 0.0:
			screen.body.scroll_to(maxf(at - 24.0, 0.0))
			await _frames(3)
		print("CLUB squad_rows=%d at=%.1f scroll=%.1f" % [rows, at, screen.body.scroll])
		await _shot_to("keeper_stand_in_club", OUT, 6)
		scene.wiki_host.close()
		await _frames(2)

	func _pose_briefing(season: LeagueSeason, fixture: Dictionary) -> void:
		scene.dev.ui_scale = 0.0
		scene.hud_scale = 1.0
		scene.chrome_scale = 1.0
		scene.touch = false
		scene._sync_overlay_scale()
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		season.save.set_date(str(fixture["kickoff"]))
		season.save.set_matchday(int(fixture["matchday"]))
		league.show_season(season)
		await _frames(2)
		season.set_watch(str(fixture["id"]), true)
		league.screen.refresh()
		league.screen.click("fixture:" + str(fixture["id"]))
		await _frames(5)
		scene.prematch.sync(Transform2D.IDENTITY, 1.0, false)
		await _frames(3)
		var shown := ""
		if scene.prematch.screen != null:
			shown = str(scene.prematch.screen.view.get("home_stand_in", ""))
		print("BRIEFING open=%s stand_in_home=%s kick=%s" % [scene.prematch.is_open(), shown,
			str(scene.prematch.screen.view.get("kick", "")) if scene.prematch.screen != null else ""])
		await _shot_to("keeper_stand_in_prematch", OUT, 6)

class injury_change_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #919: the live dugout card and commentary carry the
	## injury change, and an unreplaced knock states the real reason without
	## spending a window.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=injury_change_shots


	const OUT := "res://shots"
	const PHONE := Vector2i(913, 411)


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1600, 900)
		boot()
		await _frames(4)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene.fixture.start("ENG-MUN1", "ENG-MCI1")
		await _frames(3)
		scene.set_process(false)
		var eng = scene.engine
		eng.half = 2
		eng.phase = "restart"
		eng.clock = 63.0 * 60.0
		eng.stoppage_seq += 1
		var hurt = _outfield(eng, 0)
		eng._injure(hurt)
		_print_events(eng, "replaced")
		scene.hud.manager_card.tick(0.016, eng, scene)
		scene.hud.ticker.tick(0.016, eng, {"paused": false, "mode": "full", "fast_mode": false})
		scene.hud.queue_redraw()
		await _shot_to("injury_change_desktop", OUT, 6)
		eng.teams[0]["windows_used"] = int(eng.teams[0]["window_limit"])
		eng.stoppage_seq += 1
		var hurt2 = _outfield(eng, 0)
		eng._injure(hurt2)
		_print_events(eng, "no_window")
		scene.hud.manager_card.tick(0.016, eng, scene)
		scene.hud.ticker.tick(0.016, eng, {"paused": false, "mode": "full", "fast_mode": false})
		scene.hud.queue_redraw()
		await _shot_to("injury_no_window_desktop", OUT, 6)
		_phone_window()
		scene.touch = true
		scene.hud.touch = true
		scene.hud.queue_redraw()
		await _shot_to("injury_change_phone", OUT, 6)
		print("EXIT done")
		quit()


	func _phone_window() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = PHONE * 2
		DisplayServer.window_set_size(PHONE * 2)
		scene.hud_scale = 2.0
		scene.hud.ui_scale = 2.0
		scene.hud.touch = true
		scene.hud_layer.transform = Transform2D.IDENTITY.scaled(Vector2(2, 2))
		print("PHONE size=%s design=%s hud_scale=%.2f touch=%s" % [str(root.size),
			str(root.get_visible_rect().size / 2.0), float(scene.hud_scale), str(scene.hud.touch)])


	func _outfield(eng, t: int):
		for p in eng.players:
			if p.team == t and not p.is_gk and not p.sent_off and p.id < 200:
				return p
		return null


	func _print_events(eng, label: String) -> void:
		for e in eng.events:
			var kind := str(e.get("type", ""))
			if kind != "injury" and kind != "substitution":
				continue
			print("%s %s reason=%s headcount=%d text=%s" % [label, kind.to_upper(),
				str(e.get("reason", "")), int(e.get("headcount", 0)), str(e.get("text", ""))])


class multi_sub_change_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #2121: a double or triple substitution batch shows
	## every change on one grouped manager toast card and the dugout counters
	## count each change once and the shared window once.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=multi_sub_change_shots


	const OUT := "res://shots"
	const PHONE := Vector2i(913, 411)


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1600, 900)
		boot()
		await _frames(4)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene.fixture.start("ENG-MUN1", "ENG-MCI1")
		await _frames(3)
		scene.set_process(false)
		scene.match_time = 10.0
		var eng = scene.engine
		eng.half = 2
		eng.phase = "restart"
		eng.clock = 72.0 * 60.0
		eng.stoppage_seq += 1
		_tire_side(eng, 0, 0.20)
		_do_batch(eng, 0, 2)
		_tick_hud(eng)
		await _shot_to("multi_sub_double_desktop", OUT, 6)
		scene.hud.open_dugout()
		scene.hud.queue_redraw()
		await _shot_to("multi_sub_dugout_desktop", OUT, 6)
		scene.hud.close_dugout()
		eng.stoppage_seq += 1
		eng.clock = 78.0 * 60.0
		_tire_side(eng, 1, 0.18)
		_do_batch(eng, 1, 3)
		_tick_hud(eng)
		_phone_window()
		scene.touch = true
		scene.hud.touch = true
		scene.hud.queue_redraw()
		await _shot_to("multi_sub_triple_phone", OUT, 6)
		print("EXIT done")
		quit()


	func _tire_side(eng, t: int, stamina: float) -> void:
		for p in eng.players:
			if p.team == t and not p.is_gk and not p.sent_off and p.id < 200:
				p.stamina = stamina


	func _do_batch(eng, t: int, count: int) -> void:
		for i in range(count):
			var off = MatchManagerSubs.candidate(eng.manager, t)
			if off == null:
				break
			var meta := {"batch_size": count, "batch_index": i,
				"stoppage_seq": eng.stoppage_seq,
				"tired_roll_over_cap": false, "follow_roll_over_cap": false}
			MatchManagerSubs.do_sub(eng.manager, t, off, false, "tired", meta, false)
		eng.manager.last_sub[t] = eng.clock


	func _tick_hud(eng) -> void:
		scene.hud.manager_card.tick(0.016, eng, scene)
		scene.hud.ticker.tick(0.016, eng, {"paused": false, "mode": "full", "fast_mode": false})
		scene.hud.queue_redraw()


	func _phone_window() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = PHONE * 2
		DisplayServer.window_set_size(PHONE * 2)
		scene.hud_scale = 2.0
		scene.hud.ui_scale = 2.0
		scene.hud.touch = true
		scene.hud_layer.transform = Transform2D.IDENTITY.scaled(Vector2(2, 2))


class match_mode_shots extends "res://tools/shots/scenario.gd":


	## Evidence capture for issue #164 (sub-issues #165/#166): the third match view.
	##
	## Boots the real game scene and shoots:
	##
	##   * Highlights simming: the "next chance" chip, the status line, the bar door,
	##   * Goals only simming: the "next goal" chip, `GOALS ONLY · SIMMING 24x`,
	##   * Goals only live: a goal replay open, the status line reading `· LIVE`,
	##   * Full Match: the speed on the status line and the door reading FULL MATCH,
	##   * the Settings sheet with each of the three segments chosen,
	##   * the phone design space: the match bar door and the Settings row.
	##
	## Writes a PNG per pose into `res://shots/` and prints the geometry it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=match_mode_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		# #157: the briefing comes before the sim, so kick it off.
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")
			await _frames(2)
		# The poses are stills: leave the loop un-paused so the status line reads the
		# view, and stop the scene's tick so nothing moves between posing and capture.
		scene.paused = false
		scene.set_process(false)
		scene.engine.clock = 63.0 * 60.0
		scene.engine.score[0] = 2
		scene.engine.score[1] = 1
		scene.match_time = 14.0
		scene.hud.set_hud_visible(true, true)
		# Highlights simming: the chip waits on the next chance.
		scene.view.set_mode("highlights")
		scene.fast_mode = true
		scene.hud.queue_redraw()
		await _shot("issue164_highlights_simming", 6)
		_print_state("highlights simming")
		# Goals only simming: the chip waits on the next goal.
		scene.view.set_mode("goals")
		scene.fast_mode = true
		scene.hud.queue_redraw()
		await _shot("issue164_goals_simming", 6)
		_print_state("goals only simming")
		# Goals only live: a goal replay is open, so the status line reads LIVE.
		scene.in_highlight = true
		scene.fast_mode = false
		scene.highlight_until = scene.engine.clock + 12.0
		scene.replay_banner = 2.2
		scene.hud.queue_redraw()
		await _shot("issue164_goals_live", 6)
		_print_state("goals only live")
		# Full match: the player's speed runs the match.
		scene.view.set_mode("full")
		scene.speed = 2.0
		scene.replay_banner = 0.0
		scene.hud.queue_redraw()
		await _shot("issue164_full_match", 6)
		_print_state("full match 2x")
		# The Settings sheet: each segment chosen in turn.
		scene.hud.set_hud_visible(true)
		scene.menus.open_settings()
		var shell = scene.menus.shell
		var segs: Array = []
		for mode in Prefs.MODES:
			segs.append(shell.settings.rect_for("mode:" + mode))
		for i in range(segs.size()):
			shell.click((segs[i] as Rect2).get_center())
			await _shot("issue164_settings_%s" % Prefs.MODES[i])
			_print_settings(str(Prefs.MODES[i]))
		shell.click((segs[1] as Rect2).get_center())
		scene.menus.close()
		# Phone design space: the same two surfaces at the handset scale.
		scene.dev.ui_scale = 2.2
		scene._sync_overlay_scale()
		scene.hud_layer.visible = true
		scene.view.set_mode("goals")
		scene.fast_mode = true
		scene.hud.queue_redraw()
		await _shot("issue164_phone_goals_simming", 6)
		_print_state("phone goals simming")
		scene.menus.open_settings()
		await _shot("issue164_phone_settings", 6)
		_print_settings("phone goals")
		scene.menus.close()
		# A portrait design space: the card is narrower than the inline threshold, so
		# the MATCH VIEW title stacks above its segments instead of sharing the line.
		DisplayServer.window_set_size(Vector2i(1200, 1400))
		await _frames(4)
		scene.dev.ui_scale = 3.2
		scene._sync_overlay_scale()
		scene.menus.open_settings()
		await _shot("issue164_portrait_settings", 6)
		_print_settings("portrait goals")
		scene.menus.close()
		# Leave the developer's own prefs as they were: the captures must not decide
		# how the next launch opens.
		Prefs.save_mode(Prefs.DEFAULT_MODE)
		scene.view.set_mode(Prefs.DEFAULT_MODE)
		print("EXIT mode=", scene.mode, " touch=", scene.touch, " scale=", scene.hud_scale)
		quit()

	func _print_state(label: String) -> void:
		var p := HudPaint.new(scene.hud.chrome, scene.hud.design_vp())
		var specs: Array = scene.hud.controls_band.control_specs(p, scene, scene.touch)
		var door := ""
		for spec in specs:
			if str(spec[0]) == "mode":
				door = str(spec[1])
		var label_line: String = scene.hud.roster_band.state_label(HudMatchContext.read_scene(scene), scene.hud.controls_band.speed_label(scene))
		var chip := "" if scene.mode == "full" else HudTopBand.sim_chip_label(scene.mode)
		print("%s: mode=%s door=%s chip=%s status=%s fast=%s" % [label, scene.mode, door,
			chip, label_line, scene.fast_mode])

	func _print_settings(label: String) -> void:
		var sheet = scene.menus.shell.settings
		var segs: Array = []
		for mode in Prefs.MODES:
			segs.append(sheet.rect_for("mode:" + mode))
		print("%s: settings card=%s mode=%s segs=%s" % [label, sheet.rect_for("card"),
			scene.menus.shell.match_mode, segs])

class own_goal_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #936: an auto fixture marks its own goals.
	##
	## Settles a generated season, prints how many goals and own goals the save
	## holds, and — for the first marked fixture — prints the report's `(OG)` line
	## and the tagged defender's player match-by-match row. Also runs the
	## match-report oracle over the settled save so the run proves the mark is
	## lawful.
	##
	##   godot --headless --path . --script res://tools/shots/run.gd -- --theme=own_goal_shots


	const SEED := 9001
	const DAYS := 6


	func _initialize() -> void:
		MatchReportConstraints.assert_on_breach = false
		var built := LeagueSeason.create("Own Goal Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if built == null:
			print("EXIT could not create a season")
			quit(1)
			return
		for i in range(DAYS):
			built.advance()
		var goals := 0
		var own := 0
		var shown := ""
		for fx in built.record.fixtures.all():
			if str(fx.get("status", "")) != "played":
				continue
			for e in built.record.report.events(str(fx["id"])):
				if str(e.get("kind", "")) != "goal":
					continue
				goals += 1
				if int(e.get("own_goal", 0)) == 1:
					own += 1
					if shown == "":
						shown = str(fx["id"])
		print("EVIDENCE goals=%d own=%d" % [goals, own])
		if shown != "":
			_report(built, shown)
		var report := MatchReportConstraints.scan("report")
		var clips := MatchReportConstraints.scan("clips")
		print("ORACLE report_ok=%s clips_ok=%s" % [str(report.get("ok", false)),
			str(clips.get("ok", false))])
		if not bool(report.get("ok", false)):
			print("REPORT BREACHES ", JSON.stringify(report.get("breaches")))
		if not bool(clips.get("ok", false)):
			print("CLIP BREACHES ", JSON.stringify(clips.get("breaches")))
		built.close()
		quit(0)

	func _report(season: LeagueSeason, fixture_id: String) -> void:
		var report := season.report(fixture_id)
		for row in LeagueRoundup.sides(report).values():
			for e in row:
				print("LINE %s" % LeagueRoundup.line(e))
		for e in season.record.report.events(fixture_id):
			if int(e.get("own_goal", 0)) != 1:
				continue
			var player_id := str(e.get("player_id", ""))
			var player := PLRepository.shared().player(player_id)
			var club_id := str(player.get("club_id", ""))
			if club_id == "":
				continue
			print("PLAYER %s" % str(player.get("name", "")))
			for fx in LeagueLedger.player_events(player_id, club_id, 10):
				if str(fx["fixture_id"]) != fixture_id:
					continue
				print("PART %s" % WikiPlayerLog.parts(fx["events"]))
				break
			break

class player_log_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for DR-20261127-10: a player page lists his season match by
	## match. Boots the real game, builds a generated season, plays three rounds, opens
	## the leading scorer's page over the season, and writes a desktop and a handheld
	## pose into `res://shots/`. Run it on a display; a headless run has no frame.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=player_log_shots


	const SEED := 2031


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Player Log Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		for i in range(3):
			season.advance()
		var scorer: Dictionary = season.record.report.top_scorers(1)[0]
		league.show_season(season)
		await _frames(2)
		scene.wiki_host.open_page_over_league(WikiModel.PLAYER, str(scorer["player_id"]))
		await _frames(2)
		var body = scene.wiki_host.screen.body
		body.scroll_to(100000.0)
		var vp: Vector2 = scene.get_viewport_rect().size
		await _shot_named("player_log", func(img: Image) -> String: return "%s_%s" % ["player_log", "desktop" if img.get_width() >= 1400 else "phone"], 6)
		print("LOG player=", scorer["name"], " rows=", _log_rows(body).size(),
			" window=", int(vp.x), "x", int(vp.y))
		scene.dev.ui_scale = 0.0
		scene._sync_overlay_scale()
		print("EXIT season=", season.save.slug)
		quit()

	func _log_rows(body) -> Array:
		var out: Array = []
		var inside := false
		for row in body.rows():
			var kind := str(row.get("k", ""))
			if kind == "thead":
				inside = (row.get("cols", []) as Array).has("HIS PART")
				continue
			if inside and kind == "trow":
				out.append(row)
		return out

class position_race_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the club page's season position race (DR-20261128-10).
	##
	## Boots the real game scene, builds a generated season, plays ten matchdays,
	## opens the league leader's club page and scrolls its body to the chart, then
	## shoots the desktop size and the two handset poses. Each pose prints the
	## chart's laid rect and the days it carries, so the pixels can be checked
	## against the geometry. Writes `res://shots/position_race_<pose>.png`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=position_race_shots


	const SEED := 1128


	var season: LeagueSeason = null

	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		season = LeagueSeason.create("Position Race Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("SKIP no season")
			quit()
			return
		for i in range(10):
			season.advance()
		scene.menus.league.show_season(season)
		await _frames(3)
		var leader := str((LeagueLedger.table("PL")[0] as Dictionary)["club_id"])
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, leader)
		await _frames(3)
		print("CLUB %s" % leader)
		await _pose("desktop_1600", 0.0)
		await _pose("phone_411", maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
		await _pose("phone_360", maxf(scene.get_viewport().get_visible_rect().size.y / 360.0, 1.0))
		scene.wiki_host.close()
		season.close()
		await _frames(2)
		print("EXIT")
		quit()

	func _pose(name: String, ui_scale: float) -> void:
		scene.dev.ui_scale = ui_scale
		scene._sync_overlay_scale()
		scene.wiki_host.sync_scale()
		scene.wiki_host.screen.sync.refresh()
		await _frames(3)
		var screen = scene.wiki_host.screen
		var spark := {}
		for row in screen.body.rows():
			if str(row["k"]) == "spark":
				spark = row
		if spark.is_empty():
			print("RACE %s none" % name)
			await _shot("position_race_" + name)
			return
		screen.body.scroll_to(maxf((spark["rect"] as Rect2).position.y - 120.0, 0.0))
		await _frames(3)
		print("RACE %s vp=%s compact=%s rect=%s scroll=%.1f" % [
			name, str(screen.design_vp()), str(screen.is_compact()), str(spark["rect"]),
			screen.body.scroll])
		await _shot("position_race_" + name)

class pre_match_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the pre-match briefing and season availability (#155–#157).
	##
	## Boots the real game, builds a season, plays two rounds, rules a few players out
	## on both sides, and writes the poses the feature shows: the league briefing on
	## a desktop window, the same briefing at handheld scale, and a single-match
	## briefing. Run it on a display — a headless run has no frame to read back.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=pre_match_shots


	const SEED := 2031


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Briefing Season", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		# Two played rounds, so the briefing has form and a table place to read.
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
		var date := str(fixture["kickoff"])
		_rule_out(home, date, 0)
		_rule_out(away, date, 1)
		season.save.set_date(date)
		season.save.set_matchday(int(fixture["matchday"]))
		league.show_season(season)
		await _frames(2)
		# A watched fixture goes Continue → briefing, exactly as a player sees it.
		season.set_watch(str(fixture["id"]), true)
		league.screen.refresh()
		league.screen.click("fixture:" + str(fixture["id"]))
		await _frames(4)
		print("BRIEFING open=", scene.prematch.is_open(), " fixture=", fixture["id"],
			" date=", FixtureCalendar.day_label(date), " md=", int(fixture["matchday"]))
		await _shot("prematch_desktop", 6)
		# The same briefing at handheld scale: the phone layout, touch copy.
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
		scene._sync_overlay_scale()
		await _shot("prematch_phone", 6)
		scene.prematch.close()
		# A single-match kick-off: the friendly caption, KICK OFF and no absences.
		scene.dev.ui_scale = 0.0
		scene._sync_overlay_scale()
		scene.prematch.ask(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null), Callable(), Callable())
		await _shot("prematch_friendly", 6)
		print("EXIT season=", season.save.slug, " date=", date)
		quit()

	## One side of the briefing, ruled out three ways: a knock, a long term and a ban.
	func _rule_out(club: String, date: String, side: int) -> void:
		var xi := LineupSelection.pick(TeamData.get_team(club))
		if xi.size() < 3:
			return
		if side == 0:
			SeasonAvailability.injure(str(xi[0]["id"]), club, date, "muscle", 21, 1.0)
			SeasonAvailability.injure(str(xi[1]["id"]), club, date, "ligament", 60, 1.0)
			SeasonAvailability.suspend(str(xi[2]["id"]), club, 2, "red", date)
		else:
			SeasonAvailability.injure(str(xi[0]["id"]), club, date, "knock", 6, 1.0)
			SeasonAvailability.suspend(str(xi[1]["id"]), club, 1, "second_yellow", date)

class report_event_lines_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #902: a played fixture's match report draws one
	## score line and two columns of line-only event rows, not one full result card
	## per event. Boots the real game, builds a generated season, settles a fixture
	## day, opens the report of the day's widest played fixture, then walks the
	## settled strip and prints what it laid out (score label, line rects, inks,
	## commentary) beside the desktop and phone shots. Writes a PNG per pose into
	## `res://shots/`; run it on a display (or under `xvfb-run`).
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=report_event_lines_shots


	const SEED := 2026
	const NAME := "Report Lines Evidence"


	var league: LeagueHost = null
	var held := ""

	func _initialize() -> void:
		boot()
		await _frames(3)
		league = scene.menus.league
		var season := LeagueSeason.create(NAME, "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		season.advance()
		league.show_season(season)
		await _frames(3)
		held = _best_fixture(season)
		if held == "":
			print("EXIT no played fixture with two goals")
			quit()
			return
		league.screen.pages.show_report(held)
		await _frames(4)
		var stored: Dictionary = season.report(held)
		print("REPORT mode=", league.screen.mode, " fixture=", held,
			" score=", str(stored.get("score", [])), " events=", (stored.get("events", []) as Array).size(),
			" vp=", league.screen.design_vp())
		await _shot_with("issue-902-report-desktop", func() -> void: _report("issue-902-report-desktop"), 6)
		_scale_to(411.0)
		league.screen.refresh()
		await _frames(4)
		print("PHONE vp=", league.screen.design_vp())
		await _shot_with("issue-902-report-phone", func() -> void: _report("issue-902-report-phone"), 6)
		print("EXIT ok")
		quit()

	func _best_fixture(season) -> String:
		var best := ""
		var best_score := -1
		for fx in season.record.fixtures.all():
			var id := str(fx.get("id", ""))
			var report: Dictionary = season.report(id)
			if not bool(report.get("played", false)):
				continue
			var home := 0
			var away := 0
			for e in report.get("events", []):
				if not LeagueRoundup.is_goal(e):
					continue
				if str((e as Dictionary).get("club_id", "")) == str(fx.get("away_club_id", "")):
					away += 1
				else:
					home += 1
			if home + away < 2:
				continue
			var score := home + away
			if home > 0 and away > 0:
				score += 10
			if score > best_score:
				best_score = score
				best = id
		return best

	func _buttons() -> String:
		var out: Array = []
		for item in league.screen.buttons:
			out.append(str(item.get("id", "")))
		return "[" + ", ".join(PackedStringArray(out)) + "]"

	func _scale_to(design_h: float) -> void:
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / design_h
		scene._sync_overlay_scale()

	func _report(name: String) -> void:
		var board: Control = league.screen.sheets.book.report_layer()
		var strip := board.get_node("Results") as ResultEventList
		var score := board.get_node("Score") as Label
		var out: Array = ["vp=%s" % league.screen.design_vp()]
		out.append("score=%s visible=%s" % [score.text, str(score.visible)])
		var cards := 0
		for card in strip._cards:
			if (card as Control).visible:
				cards += 1
		out.append("result_cards=%d" % cards)
		var lines_pool: Variant = strip.get("_lines")
		var lines := 0
		if lines_pool is Array:
			for line in lines_pool:
				if not (line as Control).visible:
					continue
				lines += 1
				var node := line as ResultEventLine
				out.append("line %s %s %s rect=%s ink=%s" % [node.minute.text, str(node.mark.kind),
					node.detail.text, str((line as Control).get_rect()),
					str(node.detail.get_theme_color("font_color"))])
		out.append("lines=%d" % lines)
		var comments: Array = []
		var comment_pool: Variant = strip.get("_comments")
		if comment_pool is Array:
			for label in comment_pool:
				if (label as Control).visible:
					comments.append(str((label as Label).text))
		out.append("comments=%s" % str(comments))
		var kinds := {}
		for item in league.screen.body.content:
			var kind := str(item.get("kind", ""))
			kinds[kind] = int(kinds.get(kind, 0)) + 1
		out.append("kinds=%s" % str(kinds))
		var rows: Array = []
		for item in league.screen.body.content:
			var kind := str(item.get("kind", ""))
			if kind in ["event", "play"]:
				rows.append("%s %s room=%s" % [kind, str(item.get("rect")), str(item.get("room", "-"))])
		out.append("rows=%s" % str(rows))
		out.append("doors=%s" % _buttons())
		print("REPORT ", name, " ", " | ".join(PackedStringArray(out)))

class restart_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the dead-ball restart design (#904): the 9.15 m ring at
	## a corner and a free kick, and the taker / wait / aim read out. Writes one PNG
	## per pose into `res://shots/`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=restart_shots


	func _initialize() -> void:
		boot()
		await _frames(6)
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		await _frames(4)
		scene.prematch._on_kick()
		await _frames(10)
		scene.set_process(false)
		scene.actors.set_process(false)
		var eng = scene.engine
		eng.phase = "play"
		eng.clock = 1200.0
		_corner(eng)
		await _frames(20)
		await _shot_named("restart_904_corner", func(img: Image) -> String: return "restart_904_corner" + ("_phone" if scene.dev != null and float(scene.dev.ui_scale) > 1.5 else ""), 0)
		_free_kick(eng)
		await _frames(20)
		await _shot_named("restart_904_free_kick", func(img: Image) -> String: return "restart_904_free_kick" + ("_phone" if scene.dev != null and float(scene.dev.ui_scale) > 1.5 else ""), 0)
		_goal_kick(eng)
		await _frames(20)
		_print_goal_kick(eng)
		await _frames(3)
		await _shot_named("restart_1688_goal_kick", func(img: Image) -> String: return "restart_1688_goal_kick", 2)
		_chase(eng)
		_print_chase(eng)
		await _frames(3)
		await _shot_named("restart_1790_goal_kick_chase", func(img: Image) -> String: return "restart_1790_goal_kick_chase", 2)
		quit()

	func _corner(eng) -> void:
		var spot: Vector2 = Vector2(eng.L, 0.0)
		eng._start_restart("corner", 0, spot)
		var taker = eng.by_id.get(int(eng.restart["taker"]), null)
		print("CORNER taker=%s id=%s wait=%.1f base=%.1f" % [
			taker.name if taker != null else "?", eng.restart["taker"],
			float(eng.restart_timer), float(eng.restart["base_delay"])])
		var close := 999.0
		for q in eng.players:
			if q.team == 1 and not q.sent_off:
				close = minf(close, q.pos.distance_to(spot))
		print("CORNER nearest_opponent=%.2f m" % close)
		print("CORNER routine=%s aim_y=%.2f" % [
			eng.manager.tactics_for(0).corner_routine(), eng._corner_aim(0, spot)])
		scene.cam.position = Vector2(98.0, 12.0)
		scene.cam.zoom = Vector2(24.0, 24.0)

	func _goal_kick(eng) -> void:
		eng.phase = "play"
		var own: Vector2 = eng.own_goal_pos(0)
		var y := 24.0
		for q in eng.players:
			if q.team != 1 or q.sent_off or q.is_gk:
				continue
			q.pos = Vector2(eng.pitch_x(0, 8.0), y)
			q.target = q.pos
			y += 3.0
		var inside_before := 0
		for q in eng.players:
			if q.team == 1 and not q.sent_off and MatchRestartGeometry.box_inside(q.pos, own.x):
				inside_before += 1
		eng._start_restart("goal_kick", 0, eng.goal_kick_pos(0))
		var inside_after := 0
		var nearest := 999.0
		for q in eng.players:
			if q.team != 1 or q.sent_off:
				continue
			if MatchRestartGeometry.box_inside(q.pos, own.x):
				inside_after += 1
			nearest = minf(nearest, q.pos.x - MatchRestartGeometry.box_front_x(own.x))
		print("GOALKICK inside_before=%d inside_after=%d front=%.1f nearest_gap=%.2f" % [
			inside_before, inside_after, MatchRestartGeometry.box_front_x(own.x), nearest])
		scene.cam.position = Vector2(14.0, 34.0)
		scene.cam.zoom = Vector2(24.0, 24.0)


	func _print_goal_kick(eng) -> void:
		if scene.actors != null:
			scene.actors.queue_redraw()
		var own_x: float = eng.own_goal_pos(0).x
		var xs: Array = []
		var inside := 0
		for q in eng.players:
			if q.team != 1 or q.sent_off:
				continue
			xs.append(snappedf(q.pos.x, 0.1))
			if MatchRestartGeometry.box_inside(q.pos, own_x):
				inside += 1
		print("GOALKICK after=%s inside=%d" % [str(xs), inside])


	func _chase(eng) -> void:
		eng.phase = "play"
		var own: Vector2 = eng.own_goal_pos(0)
		var spot: Vector2 = eng.goal_kick_pos(0)
		var y := 26.0
		var mate = null
		for q in eng.players:
			if q.team == 0 and not q.sent_off and not q.is_gk and mate == null:
				mate = q
				q.pos = spot + Vector2(0.0, 1.0)
				q.target = spot
				q.vel = Vector2.ZERO
			if q.team != 1 or q.sent_off or q.is_gk:
				continue
			q.pos = Vector2(MatchRestartGeometry.box_front_x(own.x) - 0.6, y)
			q.target = Vector2(eng.pitch_x(0, 8.0), y)
			q.vel = Vector2(-8.0, 0.0)
			y += 3.0
		eng.ball.last_touch_team = 1
		eng._start_restart("goal_kick", 0, spot)
		eng.restart_timer = 2.4
		for _i in range(24):
			eng.tick()
		if scene.actors != null:
			scene.actors.queue_redraw()

	func _print_chase(eng) -> void:
		var own_x: float = eng.own_goal_pos(0).x
		var spot: Vector2 = eng.goal_kick_pos(0)
		var inside := 0
		var nearest_opp := 999.0
		for q in eng.players:
			if q.team != 1 or q.sent_off:
				continue
			if MatchRestartGeometry.box_inside(q.pos, own_x):
				inside += 1
			nearest_opp = minf(nearest_opp, q.pos.x - MatchRestartGeometry.box_front_x(own_x))
		var nearest_mate := 999.0
		for q in eng.players:
			if q.team != 0 or q.sent_off:
				continue
			if q.id == int(eng.restart.get("taker", -1)):
				continue
			nearest_mate = minf(nearest_mate, q.pos.distance_to(spot))
		print("CHASE phase=%s inside=%d nearest_opp_gap=%.2f nearest_mate_gap=%.2f" % [
			str(eng.phase), inside, nearest_opp, nearest_mate])


	func _free_kick(eng) -> void:
		var spot: Vector2 = Vector2(84.0, 34.0)
		eng.phase = "play"
		eng._start_restart("free_kick", 0, spot)
		var taker = eng.by_id.get(int(eng.restart["taker"]), null)
		print("FREEKICK taker=%s id=%s wait=%.1f base=%.1f" % [
			taker.name if taker != null else "?", eng.restart["taker"],
			float(eng.restart_timer), float(eng.restart["base_delay"])])
		var close := 999.0
		var on_line := 0
		for q in eng.players:
			if q.team == 1 and not q.sent_off:
				close = minf(close, q.pos.distance_to(spot))
				if absf(q.pos.x - eng.own_goal_pos(1).x) < 0.01:
					on_line += 1
		print("FREEKICK nearest_opponent=%.2f m goal_line_stands=%d" % [close, on_line])
		scene.cam.position = Vector2(88.0, 34.0)
		scene.cam.zoom = Vector2(20.0, 20.0)

class ux_catalogue_shots extends "res://tools/shots/scenario.gd":

	## UX VLM catalogue captures: one 1600x900 PNG per catalogue screen id under
	## `shots/ux_vlm/<id>.png`. Pass `--screens=id,id` to shoot a subset (PR gate);
	## omit it to shoot the full catalogue (tier-2).
	##
	##   xvfb-run -a --server-args="-screen 0 1920x1080x24" \
	##     godot --path . --resolution 1600x900 \
	##       --script res://tools/shots/run.gd -- --theme=ux_catalogue_shots --screens=new-league,league-hub


	const SEED := 3370
	const OUT_DIR := "res://shots/ux_vlm"
	const AUDIT_SUBPOSES := {
		"encyclopedia": ["encyclopedia-club", "encyclopedia-manager",
			"encyclopedia-player-simplified", "encyclopedia-player-full", "encyclopedia-drawer"],
		"league-hub": ["league-hub-headlines", "league-hub-banner", "league-hub-drawer",
			"league-hub-modal"],
		"match-report": ["match-report-stories"],
		"match-hud": ["match-hud-active"],
	}
	const AUDIT_SUBPOSE_MANIFESTS := {
		"encyclopedia-club": [
			{"type": "Label", "scope": "WikiScreen", "nonempty": true, "min": 3,
				"label": "visible non-empty Label in WikiScreen"},
		],
		"encyclopedia-manager": [
			{"type": "Label", "scope": "WikiScreen", "nonempty": true, "min": 3,
				"label": "visible non-empty Label in WikiScreen"},
		],
		"encyclopedia-player-simplified": [
			{"type": "Label", "scope": "WikiScreen", "nonempty": true, "min": 3,
				"label": "visible non-empty Label in WikiScreen"},
		],
		"encyclopedia-player-full": [
			{"type": "Label", "scope": "WikiScreen", "nonempty": true, "min": 3,
				"label": "visible non-empty Label in WikiScreen"},
		],
		"encyclopedia-drawer": [
			{"type": "Label", "scope": "WikiScreen", "nonempty": true, "min": 3,
				"label": "visible non-empty Label in WikiScreen"},
			{"type": "Label", "names": ["Detail"], "scope": "WikiScreen", "nonempty": true,
				"min": 1, "label": "visible expanded drawer Detail label in WikiScreen"},
		],
		"league-hub-headlines": [
			{"type": "HeadlineCard", "min": 1, "label": "visible HeadlineCard"},
			{"type": "StoryPill", "min": 1, "label": "visible StoryPill"},
			{"type": "PlanRow", "min": 1, "label": "visible PlanRow with non-empty Kick label",
				"child": {"type": "Label", "names": ["Kick"], "nonempty": true}},
			{"type": "Label", "prefixes": ["Head"], "scope": "PlanRowStrip", "nonempty": true,
				"min": 1, "label": "visible competition header Label in PlanRowStrip"},
			{"type": "PlanChip", "min": 1, "label": "visible PlanChip"},
			{"type": "Panel", "prefixes": ["Suggest"], "scope": "PlanRowStrip", "min": 1,
				"label": "visible SUGGEST WATCHES chip in PlanRowStrip",
				"child": {"type": "Label", "names": ["Text"], "nonempty": true,
					"contains": "SUGGEST"}},
		],
		"league-hub-banner": [
			{"type": "Label", "prefixes": ["Note"], "scope": "PlanRowStrip", "nonempty": true,
				"min": 1, "label": "visible Note label in PlanRowStrip"},
			{"type": "Panel", "prefixes": ["Suggest"], "scope": "PlanRowStrip", "min": 1,
				"label": "visible DISMISS chip in PlanRowStrip",
				"child": {"type": "Label", "names": ["Text"], "nonempty": true,
					"contains": "DISMISS"}},
			{"type": "PlanRow", "min": 1, "label": "visible PlanRow below banner"},
		],
		"league-hub-drawer": [
			{"type": "LeaguePanelView", "min": 1, "label": "visible LeaguePanelView"},
			{"type": "ColorRect", "names": ["Scrim"], "scope": "LeaguePanelView", "min": 1,
				"label": "visible drawer Scrim"},
			{"type": "Panel", "names": ["Drawer"], "scope": "LeaguePanelView", "min": 1,
				"label": "visible drawer Panel"},
			{"type": "Panel", "prefixes": ["Row"], "scope": "LeaguePanelView", "min": 3,
				"label": "visible navigation row Panel in LeaguePanelView",
				"child": {"type": "Label", "names": ["Label"], "nonempty": true}},
		],
		"league-hub-modal": [
			{"type": "LeagueWatchConfirm", "min": 1, "label": "visible LeagueWatchConfirm"},
			{"type": "ColorRect", "names": ["Scrim"], "scope": "LeagueWatchConfirm", "min": 1,
				"label": "visible modal Scrim"},
			{"type": "PanelContainer", "names": ["Sheet"], "scope": "LeagueWatchConfirm",
				"min": 1, "label": "visible modal Sheet"},
			{"type": "Label", "names": ["Title"], "scope": "LeagueWatchConfirm",
				"nonempty": true, "min": 1, "label": "visible modal Title"},
			{"type": "Label", "names": ["Body"], "scope": "LeagueWatchConfirm",
				"nonempty": true, "min": 1, "label": "visible modal Body"},
			{"type": "DoorButton", "scope": "LeagueWatchConfirm", "min": 2,
				"label": "visible DoorButton in LeagueWatchConfirm"},
		],
		"match-report-stories": [
			{"type": "HeadlineCard", "min": 1, "label": "visible HeadlineCard"},
			{"type": "StoryPill", "min": 1, "label": "visible StoryPill"},
			{"type": "Panel", "prefixes": ["Result"], "scope": "ReportBoard", "min": 1,
				"label": "visible Result panel in ReportBoard"},
			{"type": "Label", "prefixes": ["HeadlineHead", "Head"], "scope": "ReportBoard",
				"nonempty": true, "min": 1, "label": "visible headline Label in ReportBoard"},
		],
		"match-hud-active": [
			{"kind": "context_bool", "key": "hud_visible", "label": "active HUD slide"},
			{"kind": "context_bool", "key": "dugout_open", "label": "open tactical dugout"},
			{"kind": "context_bool", "key": "commentary_active", "label": "active commentary ticker"},
			{"kind": "context_bool", "key": "added_time_clock", "label": "added-time match clock"},
			{"kind": "hud_records", "min": 4, "label": "painted hud typography records"},
		],
	}
	const GEOMETRY_AUDIT_EXEMPTIONS := {}
	const AUDIT_CLUB := "ENG-MUN1"
	const AUDIT_PLAYER := "B. Fernandes"


	var league: LeagueHost = null
	var want: Dictionary = {}
	var audit_geometry := false
	var audit_only := false
	var audit_viewport := "desktop"
	var audit_viewports: Array = ["desktop"]
	var audit_baseline := ""
	var audit_diff_local := false
	var audit_json := ""
	var _restore_prefs := ""
	var audit_crops_dir := ".gd-tools/layout-audit-crops"
	var _crops: UiRobotAuditCrop = null
	var _baseline_keys: Dictionary = {}
	var _catalogue_ids: Dictionary = {}
	var _geom_checked := 0
	var _geom_findings: Array = []
	var _season_cache: LeagueSeason = null
	var _current_viewport := ""

	func _initialize() -> void:
		_parse_want()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
		if audit_geometry:
			_crops = UiRobotAuditCrop.new()
			_crops.configure(audit_crops_dir)
			_crops.clear_stale()
			if audit_baseline != "":
				for base_row in UiRobotAudit.load_known_findings(audit_baseline):
					if not (base_row is Dictionary):
						continue
					if str((base_row as Dictionary).get("rule", "")) == UiRobotAuditManifest.RULE:
						continue
					for vp in audit_viewports:
						if UiRobotAudit.baseline_row_applies(
								base_row as Dictionary, "shots", str(vp)):
							_baseline_keys["%s|%s" % [str(vp),
								UiRobotAudit.finding_key(base_row as Dictionary)]] = true
			_catalogue_ids.clear()
			for sid in UiRobotAudit.load_screens_yaml()["ids"]:
				_catalogue_ids[str(sid)] = true
		boot()
		await _frames(3)
		audit_viewport = str(audit_viewports[0])
		await _apply_audit_viewport()
		scene.paused = true
		if scene.actors != null:
			scene.actors.time = 0.0
			scene.actors.flash = 0.0
			scene.actors.set_process(false)
			scene.actors.queue_redraw()
		await _await_pitch()
		league = scene.menus.league
		await _maybe("main-menu", _menu)
		await _maybe("settings", _settings)
		await _maybe("quit-confirm", _quit_confirm)
		await _maybe("custom-clubs", _custom_clubs)
		await _maybe("custom-club-editor", _club_editor)
		await _maybe("custom-competitions", _custom_competitions)
		await _maybe("custom-competition-editor", _competition_editor)
		await _maybe("fixture-picker", _picker)
		await _maybe("pre-match", _pre_match)
		await _maybe("match-hud", _match_hud)
		await _maybe("match-hud-hidden", _match_hud_hidden)
		await _season_block()
		await _afc_block()
		await _maybe("encyclopedia", _wiki)
		print("EXIT density=%s window=%s want=%d" % [
			str(root.oversampling_override), str(DisplayServer.window_get_size()), want.size()])
		if audit_geometry:
			_finish_geometry_audit()
		quit()

	func _finish_geometry_audit() -> void:
		if _geom_checked == 0:
			printerr("GEOMETRY_AUDIT FAIL count=0 screens=0 (no screens audited)")
			quit(1)
			return
		var findings: Array = _geom_findings.duplicate()
		if audit_baseline != "":
			var base := UiRobotAudit.load_known_findings(audit_baseline)
			var grouped := {}
			for f in findings:
				if not (f is Dictionary):
					continue
				var vp := str((f as Dictionary).get("viewport", ""))
				if not grouped.has(vp):
					grouped[vp] = []
				(grouped[vp] as Array).append(f)
			var vps: Array = []
			for vp in audit_viewports:
				if not vps.has(str(vp)):
					vps.append(str(vp))
			for vp in grouped.keys():
				if not vps.has(str(vp)):
					vps.append(str(vp))
			var kept: Array = []
			var stale_all: Array = []
			for vp in vps:
				var rec := UiRobotAudit.reconcile_baseline(
					grouped.get(vp, []) as Array, base, "shots", str(vp))
				kept.append_array(rec["new_findings"])
				stale_all.append_array(rec["stale_baseline"])
			findings = kept
			if audit_diff_local:
				var stale_count: int = stale_all.size()
				if stale_count > 0:
					print("GEOMETRY_AUDIT WARN stale=%d" % stale_count)
			else:
				findings.append_array(stale_all)
		for f in findings:
			if str(f.get("replay_cmd", "")) == "":
				var sid := str(f.get("screen_id", ""))
				UiRobotAuditReport.stamp_catalogue(f, str(f.get("viewport", "")),
					str(f.get("viewport_size", "")), str(f.get("density", "")),
					_replay_target(sid), audit_baseline)
		if audit_json != "":
			_write_audit_json(findings)
		if findings.is_empty():
			print("GEOMETRY_AUDIT OK screens=%d findings=0" % _geom_checked)
			return
		printerr("GEOMETRY_AUDIT FAIL count=%d screens=%d" % [findings.size(), _geom_checked])
		for f in findings:
			for line in UiRobotAuditReport.console_lines(f):
				printerr(line)
		quit(1)

	func _write_audit_json(findings: Array) -> void:
		var dir := audit_json.get_base_dir()
		if not dir.is_empty():
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var f := FileAccess.open(audit_json, FileAccess.WRITE)
		if f == null:
			return
		f.store_string(JSON.stringify({
			"summary": {"screens": _geom_checked, "findings": findings.size()},
			"findings": findings,
		}, "  "))
		f.close()

	func _apply_audit_viewport() -> void:
		if _current_viewport == audit_viewport:
			return
		_current_viewport = audit_viewport
		if audit_viewport == "desktop":
			root.size = Vector2i(1600, 900)
			scene.touch = false
			if scene.get("dev") != null:
				scene.dev.ui_scale = 0.0
		else:
			var target := Vector2i(411, 914) if audit_viewport == "phone_portrait" else Vector2i(913, 411)
			root.size = target
			scene.touch = true
			if scene.get("dev") != null:
				scene.dev.ui_scale = 1.0
		scene._sync_overlay_scale()
		if scene.hud != null:
			scene.hud.queue_redraw()
		await _frames(3)

	func _parse_want() -> void:
		want.clear()
		audit_geometry = false
		audit_only = false
		audit_viewport = "desktop"
		audit_viewports = []
		var single_vp := "desktop"
		var multi_vp: Array = []
		audit_baseline = ""
		audit_diff_local = false
		audit_json = ""
		audit_crops_dir = ".gd-tools/layout-audit-crops"
		_crops = null
		_season_cache = null
		_current_viewport = ""
		_baseline_keys.clear()
		_catalogue_ids.clear()
		for arg in OS.get_cmdline_user_args():
			var text := str(arg)
			if text == "--audit-geometry":
				audit_geometry = true
				continue
			if text == "--audit-only":
				audit_geometry = true
				audit_only = true
				continue
			if text == "--audit-diff-local":
				audit_diff_local = true
				continue
			if text.begins_with("--audit-viewport="):
				single_vp = text.substr(17).strip_edges()
				continue
			if text.begins_with("--audit-viewports="):
				multi_vp.clear()
				for token in text.substr(18).split(","):
					var vp := str(token).strip_edges()
					if vp != "" and not multi_vp.has(vp):
						multi_vp.append(vp)
				continue
			if text.begins_with("--audit-baseline="):
				audit_baseline = text.substr(17).strip_edges()
				continue
			if text.begins_with("--audit-json="):
				audit_json = text.substr(13).strip_edges()
				continue
			if text.begins_with("--audit-crops-dir="):
				audit_crops_dir = text.substr(18).strip_edges()
				continue
			if not text.begins_with("--screens="):
				continue
			var raw := text.substr(10).strip_edges()
			if raw == "" or raw == "*":
				want.clear()
				continue
			for token in raw.split(","):
				var id := str(token).strip_edges()
				if id != "":
					want[id] = true
		if not multi_vp.is_empty():
			audit_viewports = multi_vp
		else:
			audit_viewports = [single_vp if single_vp != "" else "desktop"]
		audit_viewport = str(audit_viewports[0])
		if audit_diff_local and audit_baseline == "":
			audit_baseline = UiRobotAudit.KNOWN_FINDINGS_PATH

	func _needed(screen_id: String) -> bool:
		return want.is_empty() or want.has(screen_id)

	func _maybe(screen_id: String, fn: Callable) -> void:
		if _needed(screen_id):
			await fn.call()

	func _menu() -> void:
		scene.menus.close()
		scene.menus.open_menu()
		await _catalogue_shot("main-menu")

	func _settings() -> void:
		scene.menus.close()
		scene.menus.open_settings()
		await _catalogue_shot("settings")

	func _quit_confirm() -> void:
		scene.menus.close()
		scene.menus.open_menu()
		scene.menus.ask_quit()
		await _catalogue_shot("quit-confirm")

	func _custom_clubs() -> void:
		CustomClubStore.dir = "user://ux_shots_clubs"
		for name in DirAccess.get_files_at(CustomClubStore.dir):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CustomClubStore.dir.path_join(name)))
		var example: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_club_example.json"))
		CustomClubStore.write(example)
		CustomClubStore.write(CustomClubDefaults.build("Harbour Town", "modest", "SCO", SEED))
		var bad := FileAccess.open(CustomClubStore.dir.path_join("broken_club.json"), FileAccess.WRITE)
		bad.store_string("{\"format\": \"footballsim.custom_club\"")
		bad.close()
		scene.menus.close()
		scene.menus.open_menu()
		scene.menus.shell.clubs_flow.open()
		await _catalogue_shot("custom-clubs")
		scene.menus.close()
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR

	func _custom_competitions() -> void:
		CustomClubStore.dir = "user://ux_shots_clubs"
		CustomCompetitionStore.dir = "user://ux_shots_comps"
		DirAccess.make_dir_recursive_absolute(CustomCompetitionStore.dir)
		for name in DirAccess.get_files_at(CustomCompetitionStore.dir):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(
				CustomCompetitionStore.dir.path_join(name)))
		CustomClubStore.write(JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_club_example.json")))
		CustomCompetitionStore.write(JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_competition_example.json")))
		var cup := CustomCompetitionDefaults.blank("cup", SEED)
		cup["identity"].merge({"name": "Harbour Shield", "short": "Harbour Shield", "code": "HBS",
			"accent": "#c8a23a"}, true)
		CustomCompetitionStore.write(cup)
		var bad := FileAccess.open(CustomCompetitionStore.dir.path_join("broken_league.json"),
			FileAccess.WRITE)
		bad.store_string("{\"format\": \"footballsim.custom_competition\"")
		bad.close()
		scene.menus.close()
		scene.menus.open_menu()
		scene.menus.shell.comps_flow.open()
		await _catalogue_shot("custom-competitions")
		scene.menus.close()
		CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR

	func _club_editor() -> void:
		CustomClubStore.dir = "user://ux_shots_clubs"
		var example: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_club_example.json"))
		CustomClubStore.write(example)
		scene.menus.close()
		scene.menus.open_menu()
		scene.menus.shell.wizard_flow.open_edit(str(example["id"]))
		scene.menus.shell.wizard_flow.press("step:6")
		await _catalogue_shot("custom-club-editor")
		scene.menus.close()
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR

	func _competition_editor() -> void:
		CustomCompetitionStore.dir = "user://ux_shots_comps"
		CustomClubStore.dir = "user://ux_shots_clubs"
		var example: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_competition_example.json"))
		CustomClubStore.write(JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_club_example.json")))
		CustomCompetitionStore.write(example)
		scene.menus.close()
		scene.menus.open_menu()
		scene.menus.shell.comps_flow.editor.open_edit(str(example["id"]))
		scene.menus.shell.comps_flow.editor.press("step:2")
		await _catalogue_shot("custom-competition-editor")
		scene.menus.close()
		CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR

	func _picker() -> void:
		scene.menus.close()
		scene.open_select(true)
		await _catalogue_shot("fixture-picker")

	func _pre_match() -> void:
		scene.fixture.close()
		scene.menus.close()
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		await _frames(4)
		await _catalogue_shot("pre-match")

	func _match_hud() -> void:
		if scene.prematch == null or not scene.prematch.is_open():
			scene.menus.close()
			scene.fixture.close()
			scene.seeded = SEED
			scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
			await _frames(4)
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")
			await _frames(2)
		_freeze_match_pose()
		scene.seeded = SEED
		scene.new_match(SEED)
		_freeze_match_pose()
		if scene.engine != null:
			scene.engine.clock = 63.0 * 60.0
			scene.engine.half = 2
			scene.engine.teams[0]["dir"] = -1
			scene.engine.teams[1]["dir"] = 1
			scene.engine.score[0] = 2
			scene.engine.score[1] = 1
			scene.engine.stats[0]["possession"] = 50.0
			scene.engine.stats[1]["possession"] = 50.0
			scene.engine.setup_kickoff(1, false)
			for p in scene.engine.players:
				p.celebrate = 0.0
				p.vel = Vector2.ZERO
		if scene.hud != null and scene.hud.ticker != null:
			var t = scene.hud.ticker
			t.label = "KICK OFF"
			t.text = "Manchester City start the second half looking for a way back."
			t.minute = 63
			t.hold = 99.0
			t.ev_id = 9001
			t.last_clock = scene.engine.clock if scene.engine != null else 63.0 * 60.0
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _catalogue_shot("match-hud")
		if audit_geometry and _needed("match-hud"):
			await _audit_subpose("match-hud-active", "match-hud")

	func _match_hud_hidden() -> void:
		_freeze_match_pose()
		scene.hud.set_hud_visible(false, true)
		scene.hud.queue_redraw()
		await _catalogue_shot("match-hud-hidden")
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()

	func _freeze_match_pose() -> void:
		scene.paused = true
		scene.match_time = 0.0
		scene.set_process(false)
		if scene.hud != null:
			scene.hud.set_process(false)
			scene.hud.slide = 1.0 if scene.hud.hud_visible else 0.0
		if scene.actors != null:
			scene.actors.time = 0.0
			scene.actors.flash = 0.0
			scene.actors.ball_trail.clear()
			scene.actors.set_process(false)
			scene.actors.queue_redraw()

	func _showcase_pressure(season: LeagueSeason) -> void:
		if season == null or season.save == null:
			return
		var comp := str(season.save.actives[0])
		var clubs: Array = TeamData.team_ids(comp)
		if clubs.size() < 6:
			return
		var date := str(season.save.current_date())
		var si := season.save.season_index()
		for entry in [[0, 10], [1, 10], [2, 10], [3, 19], [4, 19]]:
			var club := str(clubs[int(entry[0])])
			PLDatabase.execute(
				"UPDATE club_finance SET reputation = (SELECT MAX(reputation) FROM club_finance "
				+ "WHERE club_id IN (SELECT id FROM club WHERE competition_id = ?)) "
				+ "WHERE club_id = ?;", [comp, club])
			PLDatabase.execute(
				"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
				+ "WHERE club_id = ?;", [club])
			PLDatabase.execute(
				"UPDATE league_table SET played = 10, won = 2, drawn = 2, lost = 6, points = ?, "
				+ "gf = 10, ga = 10 WHERE club_id = ? AND competition_id = ?;",
				[int(entry[1]), club, comp])
			for raw in PLDatabase.rows(
					"SELECT id FROM league_fixture WHERE competition_id = ? AND status <> 'played' "
					+ "AND (home_club_id = ? OR away_club_id = ?) ORDER BY kickoff LIMIT 4;",
					[comp, club, club]):
				PLDatabase.execute(
					"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
					+ "WHERE id = ?;", [str((raw as Dictionary)["id"])])
		var crisis := str(clubs[5])
		PLDatabase.execute(
			"UPDATE club_finance SET in_arrears = 1, ffp_state = 'breach', updated_on = ?, "
			+ "season_index = ? WHERE club_id = ?;", [date, si, crisis])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_penalty (club_id, competition_id, season_index, points, "
			+ "reason, booked_on, applied, voided, voided_on, god) "
			+ "VALUES (?, ?, ?, 4, 'breach', ?, 1, 0, '', '');", [crisis, comp, si, date])
		WorldPulse.clear_cache()


	func _prepare_job_vacancy() -> String:
		if league.screen == null or league.screen.season == null:
			return ""
		var save: LeagueSave = league.screen.season.save
		if save == null:
			return ""
		var club := str(TeamData.team_ids(str(save.actives[0]))[0])
		if str(JobSeat.row(club).get("state", "")) == JobSeat.SEATED:
			JobAppoint.sack(save, club, save.current_date(), "performance")
		_showcase_pressure(league.screen.season)
		league.screen.refresh()
		return club

	func _season_club(save: LeagueSave, index: int) -> String:
		var teams: Array = TeamData.team_ids(str(save.actives[0]))
		if index < 0 or index >= teams.size():
			return ""
		return str(teams[index])

	func _club_player(club: String) -> String:
		if club == "":
			return ""
		return str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;",
			[club]).get("id", ""))

	func _catalogue_story(save: LeagueSave, date: String, si: int,
			spec: Dictionary) -> int:
		var comp := str(save.actives[0])
		var club := _season_club(save, int(spec.get("club", 0)))
		if club == "":
			return 0
		var other := _season_club(save, int(spec.get("other", 1)))
		var category := str(spec.get("category", "transfers"))
		var kind := str(spec.get("kind", "signed"))
		var facts := NewsIngestFacts.blank()
		facts["club_id"] = club
		NewsIngestFacts.club(facts, "club_", club)
		NewsIngestFacts.competition(facts, comp)
		var player := _club_player(_season_club(save, int(spec.get("player_club", 0))))
		if player != "":
			NewsIngestFacts.player(facts, player)
		match category:
			"transfers":
				facts["from_club_id"] = other
				NewsIngestFacts.club(facts, "from_club_", other)
				facts["to_club_id"] = club
				NewsIngestFacts.club(facts, "to_club_", club)
				facts["fee"] = int(spec.get("fee", 25000000))
				facts["ask"] = int(spec.get("ask", 0))
				facts["bid"] = int(spec.get("bid", 0))
				facts["state"] = str(spec.get("state", "signed"))
			"competitions":
				var fx := {"id": str(spec.get("fixture", "catalogue-fx")), "stage": "",
					"matchday": 12, "competition_id": comp, "home_club_id": club,
					"away_club_id": other,
					"home_goals": int(spec.get("home_goals", 2)),
					"away_goals": int(spec.get("away_goals", 1)),
					"summary_only": 1 if bool(spec.get("summary_only", false)) else 0}
				NewsIngestFacts.fixture(facts, fx)
			"managers":
				facts["manager_name"] = str(spec.get("manager", "Probe Manager"))
				facts["trophy"] = str(spec.get("trophy", ""))
			"players":
				facts["days"] = int(spec.get("days", 0))
				facts["matches"] = int(spec.get("matches", 0))
				facts["grade"] = str(spec.get("grade", ""))
				facts["milestone_label"] = str(spec.get("milestone", ""))
		NewsIngestFacts.seal(facts, category, kind, date)
		return NewsStore.ingest({"category": category, "kind": kind, "date": date,
			"dedupe": "catalogue|news-%s" % str(spec.get("id", kind)),
			"saga_key": str(spec.get("saga", "")), "facts": facts,
			"ref_kind": "club", "ref_id": club,
			"visual_kind": str(spec.get("visual", "")), "season_index": si}, save)

	func _ensure_catalogue_news() -> int:
		if league.screen == null or league.screen.season == null:
			return 0
		var save: LeagueSave = league.screen.season.save
		if save == null:
			return 0
		var existing := PLDatabase.row(
			"SELECT id FROM news_article WHERE dedupe_key = 'catalogue|news-hero' LIMIT 1;")
		if existing.is_empty():
			var date := save.current_date()
			var si := save.season_index()
			var specs: Array = [
				{"id": "hero", "category": "transfers", "kind": "signed", "visual": "transfer",
					"club": 0, "other": 1, "fee": 85000000, "ask": 90000000,
					"state": "signed", "saga": "catalogue|news-hub"},
				{"id": "open", "category": "transfers", "kind": "interest_open",
					"visual": "transfer", "club": 2, "other": 0, "state": "open",
					"player_club": 2, "saga": "catalogue|news-hub"},
				{"id": "bid", "category": "transfers", "kind": "bid_raised",
					"visual": "transfer", "club": 1, "other": 2, "bid": 42000000,
					"state": "open", "player_club": 1},
				{"id": "match-a", "category": "competitions", "kind": "match_result",
					"visual": "match", "club": 2, "other": 3, "home_goals": 3,
					"away_goals": 2, "fixture": "catalogue-fx-a"},
				{"id": "match-b", "category": "competitions", "kind": "match_result",
					"visual": "match", "club": 4, "other": 5, "home_goals": 1,
					"away_goals": 1, "summary_only": true, "fixture": "catalogue-fx-b"},
				{"id": "appoint", "category": "managers", "kind": "appoint",
					"visual": "manager", "club": 3, "other": 4},
				{"id": "trophy", "category": "managers", "kind": "trophy",
					"visual": "trophy", "club": 5, "other": 0, "trophy": "MANAGER OF THE MONTH"},
				{"id": "injury", "category": "players", "kind": "injury", "visual": "medical",
					"club": 4, "other": 4, "player_club": 4, "days": 28, "grade": "moderate"},
				{"id": "milestone", "category": "players", "kind": "milestone",
					"visual": "milestone", "club": 2, "other": 2, "player_club": 2,
					"milestone": "HAT-TRICK"},
				{"id": "promotion", "category": "players", "kind": "youth_promotion",
					"visual": "milestone", "club": 1, "other": 1, "player_club": 1},
				{"id": "suspension", "category": "players", "kind": "suspension",
					"visual": "medical", "club": 0, "other": 0, "player_club": 0, "matches": 2},
				{"id": "editorial", "category": "competitions", "kind": "editorial",
					"visual": "editorial", "club": 2, "other": 1},
			]
			for raw in specs:
				_catalogue_story(save, date, si, raw as Dictionary)
			var hero_club := _season_club(save, 0)
			if hero_club != "":
				league.screen.season.set_interest(hero_club, true)
			existing = PLDatabase.row(
				"SELECT id FROM news_article WHERE dedupe_key = 'catalogue|news-hero' LIMIT 1;")
			if not existing.is_empty():
				league.screen.refresh()
		if not existing.is_empty():
			return int(existing.get("id", 0))
		var newest := PLDatabase.row(
			"SELECT id FROM news_article ORDER BY date DESC, id DESC LIMIT 1;")
		return int(newest.get("id", 0))

	func _season_block() -> void:
		var need_season := false
		for id in [
			"league-hub", "league-table", "league-rules", "league-calendar", "new-league",
			"load-league", "match-report", "league-podium", "league-system", "league-stats",
			"league-interest", "league-europe", "league-conmebol", "league-cups",
			"league-transfers", "league-networks", "league-jobs", "league-jobs-pick",
			"league-news", "league-news-hub", "league-news-article",
			"league-player-interest", "league-interest-news", "league-pulse", "league-setup",
			"league-placement", "league-afc", "league-afc-stage", "league-detail",
		]:
			if _needed(id):
				need_season = true
				break
		if not need_season:
			return
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.close()
		await _maybe("new-league", _new_league)
		await _maybe("league-placement", _league_placement)
		if _season_cache == null:
			_season_cache = LeagueSeason.create("Catalogue Season", "generated", "fixture_days", SEED,
				["PL", "BSA"], false, [], true, true)
		var season := _season_cache
		if season == null:
			print("SKIP season sheets (no season)")
			return
		await _maybe("load-league", _load_league)
		# Sheet shots grade the sheet. The match arena behind a transparent page
		# reads as a live pitch and fails contrast on empty pages.
		if scene.arena != null:
			scene.arena.visible = false
		league.show_season(season)
		await _frames(3)
		await _maybe("league-hub", func() -> void: await _catalogue_shot("league-hub"))
		await _maybe("league-table", func() -> void:
			LeagueDoors.open_table(league.screen)
			await _catalogue_shot("league-table"))
		await _maybe("league-rules", func() -> void:
			LeagueDoors.open_table(league.screen)
			await _frames(2)
			league.screen.click("rules:open")
			await _catalogue_shot("league-rules")
			var state: Dictionary = league.screen.state.rules
			league.screen.mode = LeagueScreen.MODE_RULES
			await _frames(1)
			var rows: Array = CompetitionProjection.project(league.screen.season, "PL").get(
				"rows", [])
			state["target"] = "PL"
			state["cups"] = {"FAC": "focus"}
			if rows.size() > 3:
				state["club_id"] = str((rows[3] as Dictionary).get("club_id", ""))
				state["rank"] = int((rows[3] as Dictionary).get("position", 4))
				state["playoff"] = ""
			league.screen.refresh()
			await _frames(2)
			await _shot("league_rules_what_if")
			await _frames(1))
		await _maybe("league-calendar", func() -> void:
			LeagueDoors.open_calendar(league.screen)
			await _catalogue_shot("league-calendar"))
		await _maybe("match-report", _match_report.bind(season))
		await _maybe("league-podium", func() -> void:
			LeagueDoors.read_podium(league.screen)
			await _catalogue_shot("league-podium"))
		await _maybe("league-system", func() -> void:
			LeaguePanelDoors.nav(league.screen, "system")
			await _catalogue_shot("league-system"))
		await _maybe("league-detail", func() -> void:
			LeagueDetailDoors.open(league.screen)
			await _catalogue_shot("league-detail")
			LeagueDoors.go(league.screen, LeagueScreen.MODE_HUB)
			league.screen.refresh())
		await _maybe("league-stats", func() -> void:
			LeaguePanelDoors.nav(league.screen, "stats")
			await _catalogue_shot("league-stats"))
		await _maybe("league-interest", func() -> void:
			var picked: Array = []
			var table: Array = season.record.standings.table()
			for i in range(mini(2, table.size())):
				var cid := str((table[i] as Dictionary).get("club_id", ""))
				if cid != "" and season.set_interest(cid, true):
					picked.append(cid)
			LeaguePanelDoors.nav(league.screen, "interest")
			await _catalogue_shot("league-interest")
			for cid in picked:
				season.set_interest(str(cid), false)
			league.screen.refresh())
		await _maybe("league-player-interest", func() -> void:
			LeaguePanelDoors.nav(league.screen, "player_interest")
			await _catalogue_shot("league-player-interest"))
		await _maybe("league-europe", func() -> void:
			LeaguePanelDoors.nav(league.screen, "europe")
			await _catalogue_shot("league-europe"))
		await _maybe("league-conmebol", func() -> void:
			if league.screen.season != null and league.screen.season.save != null:
				league.screen.season.save.put_meta("conmebol", "on")
				league.screen.panel.conmebol_on = true
			LeagueConmebolActions.open(league.screen)
			await _frames(3)
			await _catalogue_shot("league-conmebol"))
		await _maybe("league-cups", func() -> void:
			LeagueDoors.go(league.screen, LeagueScreen.MODE_CUPS)
			league.screen.refresh()
			await _catalogue_shot("league-cups"))
		await _maybe("league-transfers", func() -> void:
			LeaguePanelDoors.nav(league.screen, "transfers")
			await _catalogue_shot("league-transfers"))
		await _maybe("league-networks", func() -> void:
			LeaguePanelDoors.nav(league.screen, "transfers")
			await _frames(2)
			league.screen.click("transfer:networks")
			await _frames(2)
			await _catalogue_shot("league-networks"))
		await _maybe("league-jobs", func() -> void:
			LeaguePanelDoors.nav(league.screen, "jobs")
			_prepare_job_vacancy()
			await _catalogue_shot("league-jobs"))
		await _maybe("league-jobs-pick", func() -> void:
			LeaguePanelDoors.nav(league.screen, "jobs")
			var pick_club := _prepare_job_vacancy()
			if pick_club != "":
				LeagueJobDoors.press(league.screen, "jpick:%s" % pick_club)
			await _catalogue_shot("league-jobs-pick"))
		await _maybe("league-news", func() -> void:
			LeagueDoors.go(league.screen, LeagueScreen.MODE_NEWS)
			league.screen.refresh()
			await _catalogue_shot("league-news"))
		await _maybe("league-news-hub", func() -> void:
			_ensure_catalogue_news()
			LeagueNewsDoors.open_hub(league.screen, {})
			await _catalogue_shot("league-news-hub"))
		await _maybe("league-news-article", func() -> void:
			var article := _ensure_catalogue_news()
			LeagueNewsDoors.open_hub(league.screen, {})
			if article > 0:
				LeagueNewsDoors.press(league.screen, "news:open:%d" % article)
			await _catalogue_shot("league-news-article"))
		await _maybe("league-pulse", func() -> void:
			league.screen.mode = LeagueScreen.MODE_PULSE
			_showcase_pressure(league.screen.season)
			league.screen.refresh()
			await _catalogue_shot("league-pulse"))
		await _maybe("league-setup", func() -> void:
			LeagueInterest.set_setup_done(league.screen.season.save, false)
			league.screen.sheets.setup.reset()
			league.screen.mode = "setup"
			league.screen.refresh()
			await _catalogue_shot("league-setup")
			LeagueInterest.set_setup_done(league.screen.season.save, true)
			league.screen.mode = LeagueScreen.MODE_HUB
			league.screen.refresh())
		await _maybe("league-interest-news", func() -> void:
			var teams: Array = TeamData.team_ids("PL")
			var club := str(teams[0])
			var other := str(teams[1]) if teams.size() > 1 else club
			var save: LeagueSave = league.screen.season.save
			league.screen.season.set_interest(club, true)
			league.screen.season.set_interest(other, true)
			var player := str(PLDatabase.row(
				"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club]).get("id", ""))
			var other_player := str(PLDatabase.row(
				"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
				[other]).get("id", ""))
			var date := str(save.current_date())
			LeagueInterestEvent.capture_injury(save, date, club,
				player, "muscle", 21, FixtureCalendar.add_days(date, 21))
			LeagueInterestEvent.capture_suspension(save, date, other,
				other_player, "red", 2, "PL")
			var manager := str(PLDatabase.row(
				"SELECT manager_id FROM manager_contract WHERE club_id = ? AND status = 'active' "
				+ "LIMIT 1;", [other]).get("manager_id", ""))
			if manager == "":
				manager = str(JobSeat.row(other).get("manager_id", ""))
			if manager != "":
				LeagueInterestEvent.capture_job(save, date, JobNews.SACK, other, manager,
					"", "performance", 0)
			var gae := str(PLDatabase.row(
				"SELECT id FROM club WHERE name = 'Go Ahead Eagles' LIMIT 1;").get("id", ""))
			var rma := str(PLDatabase.row(
				"SELECT id FROM club WHERE name = 'Real Madrid' LIMIT 1;").get("id", ""))
			var meul := str(PLDatabase.row(
				"SELECT id FROM player WHERE name = 'M. Meulensteen' LIMIT 1;").get("id", ""))
			if gae != "" and rma != "" and meul != "":
				_saga_stage("interest_open", "2026-08-05", gae, rma, meul, "{}")
				_saga_stage("war_resolved", "2026-08-06", gae, rma, meul,
					"{\"deal_state\":\"signed\"}")
				_saga_stage("unregistered", "2026-08-06", gae, rma, meul,
					"{\"detail\":\"list_full\"}")
			league.screen.set_meta("inews_filter", "")
			LeagueDoors.go(league.screen, LeagueScreen.MODE_INTEREST_NEWS)
			league.screen.refresh()
			var reason = league.screen.get_meta("reason_layer", null)
			if reason != null:
				reason._process(0.3)
			await _catalogue_shot("league-interest-news"))
		if audit_geometry:
			for parent in ["league-hub", "match-report"]:
				if not _needed(parent):
					continue
				for sub in AUDIT_SUBPOSES.get(parent, []):
					await _audit_subpose(str(sub), parent)
		league.close()
		await _frames(2)

	func _afc_block() -> void:
		if not _needed("league-afc") and not _needed("league-afc-stage"):
			return
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.close()
		var season := TestAfcMint.create("Catalogue AFC", SEED) as LeagueSeason
		if season == null:
			print("SKIP afc sheets (no season)")
			return
		if scene.arena != null:
			scene.arena.visible = false
		league.show_season(season)
		await _frames(3)
		await _maybe("league-afc", func() -> void:
			LeaguePanelDoors.nav(league.screen, "afc")
			await _frames(3)
			var reason = league.screen.get_meta("reason_layer", null)
			if reason != null:
				reason._process(0.3)
			await _catalogue_shot("league-afc"))
		await _maybe("league-afc-stage", func() -> void:
			TestAfcMint.until(season, LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE)
			TestAfcMint.play_open(season, LeagueAfc.LEAGUE_STAGE)
			LeagueAfcActions.open(league.screen)
			LeagueContinentalDoors.open_stage_region(league.screen, LeagueAfc.ELITE, "afc:")
			await _frames(3)
			var reason = league.screen.get_meta("reason_layer", null)
			if reason != null:
				reason._process(0.3)
			await _catalogue_shot("league-afc-stage"))
		league.close()
		await _frames(2)

	func _saga_stage(kind: String, date: String, seller: String, buyer: String,
			player: String, payload: String) -> void:
		var save: LeagueSave = league.screen.season.save
		if save == null:
			return
		LeagueInterestEvent.add(save, LeagueInterestEvent.KIND_TRANSFER, kind, date, seller,
			buyer, player, "", "deal", "deal:meulensteen:1", payload,
			"shot-meulensteen|%s|%s" % [kind, date])

	func _new_league() -> void:
		scene.menus.close()
		if scene.arena != null:
			scene.arena.visible = false
		league.open_wizard()
		await _frames(4)
		if league.screen != null and league.screen.panel != null:
			league.screen.panel.settle()
		await _frames(2)
		await _catalogue_shot("new-league")
		league.close()
		await _frames(2)

	func _league_placement() -> void:
		CustomClubStore.dir = "user://ux_shots_place_clubs"
		DirAccess.make_dir_recursive_absolute(CustomClubStore.dir)
		for name in DirAccess.get_files_at(CustomClubStore.dir):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CustomClubStore.dir.path_join(name)))
		var example: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_club_example.json"))
		var placed: Dictionary = CustomClubStore.write(example).get("club", {})
		var picked: Dictionary = CustomClubStore.write(
			CustomClubDefaults.build("Harbour Rovers", "modest")).get("club", {})
		scene.menus.close()
		if scene.arena != null:
			scene.arena.visible = false
		league.open_wizard()
		await _frames(2)
		var screen: Control = league.screen
		screen.state.wizard["floors"] = LeagueFloors.floors_from(["PL"])
		screen.state.wizard["competitions"] = ["PL"]
		if LeaguePlaceDoors.divert(screen):
			LeaguePlaceDoors.pick(screen, str(placed.get("id", "")))
			LeaguePlaceDoors.swap(screen, "ENG-ARS1")
			LeaguePlaceDoors.pick(screen, str(picked.get("id", "")))
			screen.refresh()
			await _frames(4)
			await _catalogue_shot("league-placement")
		else:
			print("SKIP league-placement (no divert)")
		league.close()
		await _frames(2)
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR

	func _load_league() -> void:
		scene.menus.close()
		league.open_load()
		await _frames(4)
		await _catalogue_shot("load-league")
		league.close()
		await _frames(2)

	func _match_report(season: LeagueSeason) -> void:
		LeagueDoors.open_hub(league.screen)
		await _frames(2)
		var fx := ""
		for row in season.record.fixtures.all():
			fx = str((row as Dictionary).get("id", ""))
			if fx != "":
				break
		if fx == "":
			print("SKIP match-report (no fixture)")
			return
		league.screen.pages.show_report(fx)
		await _frames(4)
		await _catalogue_shot("match-report")

	func _wiki() -> void:
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.close()
			await _frames(3)
		scene.menus.close()
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(4)
		await _catalogue_shot("encyclopedia")
		if audit_geometry and _needed("encyclopedia"):
			for sub in AUDIT_SUBPOSES["encyclopedia"]:
				await _audit_subpose(str(sub), "encyclopedia")
		scene.wiki_host.close()
		await _frames(2)

	func _audit_subpose(sub_id: String, parent_id: String) -> void:
		match sub_id:
			"encyclopedia-club":
				scene.wiki_host.open_page(WikiModel.TEAM, AUDIT_CLUB)
				await _frames(4)
				_scroll_wiki_section("TACTICAL PROFILE")
				await _frames(3)
			"encyclopedia-manager":
				scene.wiki_host.open_page(WikiModel.MANAGER, AUDIT_CLUB)
				await _frames(4)
				_scroll_wiki_section("TEMPERAMENT")
				await _frames(3)
			"encyclopedia-player-simplified":
				_restore_prefs = await _subpose_player("SIMPLIFIED")
			"encyclopedia-player-full":
				_restore_prefs = await _subpose_player("FULL")
			"encyclopedia-drawer":
				scene.wiki_host.open_page(WikiModel.TEAM, AUDIT_CLUB)
				await _frames(4)
				_scroll_wiki_section("TACTICAL PROFILE")
				await _frames(2)
				scene.wiki_host.screen.click("bar:toggle:club:style_press")
				await _frames(3)
			"league-hub-headlines":
				await _pose_league_hub_headlines()
			"league-hub-banner":
				await _pose_league_hub_banner()
			"league-hub-drawer":
				await _pose_league_hub_drawer()
			"league-hub-modal":
				await _pose_league_hub_modal()
			"match-report-stories":
				await _pose_match_report_stories()
			"match-hud-active":
				_pose_match_hud_active()
				await _frames(3)
			_:
				return
		await _audit_pose(sub_id, parent_id)
		await _cleanup_subpose(sub_id)
		if _restore_prefs != "":
			Prefs.save_attrs(_restore_prefs)
			_restore_prefs = ""

	func _audit_pose(screen_id: String, parent_id: String) -> void:
		for raw in audit_viewports:
			audit_viewport = str(raw)
			await _apply_audit_viewport()
			await _frames(2)
			if not parent_id.is_empty():
				await _check_pose_manifest(screen_id, parent_id)
			await _audit_screen_geometry(screen_id, parent_id)
		audit_viewport = str(audit_viewports[0])
		await _apply_audit_viewport()
		await _frames(1)

	func _check_pose_manifest(sub_id: String, parent_id: String) -> void:
		var manifest: Array = AUDIT_SUBPOSE_MANIFESTS.get(sub_id, []) as Array
		var root := _active_ui_root()
		var context := _pose_manifest_context(sub_id)
		var prev := UiTypography.audit_enabled()
		if sub_id == "match-hud-active":
			UiTypography.set_audit(true)
			UiTypography.clear_records()
			if scene.hud != null:
				scene.hud.queue_redraw()
			await _frames(1)
			RenderingServer.force_draw(false)
		var findings: Array = UiRobotAudit.check_pose_manifest(sub_id, root, manifest, context)
		if sub_id == "match-hud-active":
			UiTypography.set_audit(prev)
		var tag := "1x" if audit_viewport == "desktop" else audit_viewport
		_append_geom_findings(findings, tag, parent_id)

	func _pose_manifest_context(sub_id: String) -> Dictionary:
		if sub_id != "match-hud-active":
			return {}
		var hud = scene.hud
		var eng = scene.engine
		var h_vis: bool = hud != null and bool(hud.hud_visible) and float(hud.slide) >= 0.99
		var dug: bool = hud != null and hud.dugout != null and bool(hud.dugout.visible())
		var comm: bool = hud != null and hud.ticker != null \
			and float(hud.ticker.hold) > 0.0 \
			and str(hud.ticker.text).strip_edges() != ""
		var added: bool = eng != null and eng.display_clock().contains("+")
		return {"hud_visible": h_vis, "dugout_open": dug, "commentary_active": comm,
			"added_time_clock": added}

	func _active_season() -> LeagueSeason:
		if league != null and league.screen != null and league.screen.season != null:
			return league.screen.season
		return _season_cache

	func _clear_day_watch(season: LeagueSeason) -> void:
		if season == null or season.save == null:
			return
		var date := str(season.save.current_date())
		PLDatabase.execute("UPDATE league_fixture SET watched = 0, "
			+ "watch_choice = 'unset', suggested = 0 WHERE kickoff = ? "
			+ "AND status <> 'played';", [date])
		season.record.save.touch()
		season.state_changed.emit()

	func _headline_day_ready(season: LeagueSeason) -> bool:
		if season == null or season.save == null:
			return false
		var date := str(season.save.current_date())
		var day := MatchStorylines.day(date)
		if day.is_empty():
			return false
		if (day.get("headlines", []) as Array).is_empty():
			return false
		if not bool(day.get("has_suggestions", false)):
			return false
		var entries: Dictionary = day.get("entries", {})
		if entries.is_empty():
			return false
		for raw in season.plan():
			var fx: Dictionary = raw
			var fid := str(fx.get("id", ""))
			if not entries.has(fid):
				continue
			if str((entries[fid] as Dictionary).get("tag", "")) != "":
				return true
		return false

	func _advance_to_headline_day(season: LeagueSeason, budget: Array) -> bool:
		while int(budget[0]) < 80 and not _headline_day_ready(season):
			_clear_day_watch(season)
			var adv: Dictionary = season.advance()
			budget[0] = int(budget[0]) + 1
			if bool(adv.get("complete", false)):
				break
		return _headline_day_ready(season)

	func _pose_league_hub_headlines() -> void:
		var screen: LeagueScreen = league.screen
		var season := _active_season()
		if screen == null or season == null:
			return
		var budget := [0]
		if not _advance_to_headline_day(season, budget):
			print("POSE league-hub-headlines skipped (no headline day)")
			return
		screen.pages.land_hub()
		await _frames(2)
		var date := str(season.save.current_date())
		var day := MatchStorylines.day(date)
		var entries: Dictionary = day.get("entries", {})
		var any_watched := false
		var pick := ""
		for raw in season.plan():
			var fx: Dictionary = raw
			var fid := str(fx.get("id", ""))
			if int(fx.get("watched", 0)) == 1:
				any_watched = true
			if pick == "" and entries.has(fid) \
					and str((entries[fid] as Dictionary).get("tag", "")) != "":
				pick = fid
		if not any_watched and pick != "":
			season.set_watch(pick, true)
		screen.refresh()
		await _frames(3)

	func _pose_league_hub_banner() -> void:
		var screen: LeagueScreen = league.screen
		var season := _active_season()
		if screen == null or season == null or season.save == null:
			return
		if not _headline_day_ready(season):
			var budget := [0]
			_advance_to_headline_day(season, budget)
		screen.pages.land_hub()
		await _frames(2)
		CustomClubLoadCheck.remember(season.save, ["Harbour Rovers"])
		screen.refresh()
		await _frames(3)

	func _pose_league_hub_drawer() -> void:
		var screen: LeagueScreen = league.screen
		if screen == null:
			return
		screen.pages.land_hub()
		await _frames(2)
		screen.panel.open()
		screen.panel.settle()
		screen.refresh()
		await _frames(4)

	func _pose_league_hub_modal() -> void:
		var screen: LeagueScreen = league.screen
		var season := _active_season()
		if screen == null or season == null:
			return
		screen.pages.land_hub()
		await _frames(2)
		var fx := {}
		for raw in season.plan():
			var row: Dictionary = raw
			if str(row.get("status", "")) != "played":
				fx = row
				break
		if fx.is_empty():
			return
		var sides: Array = []
		for keys in [["home", "home_abbr", "home_name"],
				["away", "away_abbr", "away_name"]]:
			var cid := str(fx.get(str(keys[0]) + "_club_id", ""))
			sides.append({"id": cid, "abbr": str(fx.get(str(keys[1]), "")),
				"name": str(fx.get(str(keys[2]), "")), "watch": true})
		var confirm: LeagueWatchConfirm = null
		if screen.input != null:
			confirm = screen.input.watch_confirm
		if confirm == null:
			return
		confirm.ask(screen, fx, sides)
		await _frames(4)

	func _settle_matchday_roundup(season: LeagueSeason, screen: LeagueScreen) -> bool:
		_clear_day_watch(season)
		screen.pages.land_hub()
		await _frames(2)
		screen.set("busy_finish", func(job: LeagueBusyJob) -> void:
			LeagueSeasonAdvanceFlow.finish_continue(screen, job))
		if not LeagueBusy.next(screen, LeagueBusy.CONTINUE,
				func() -> LeagueBusyJob: return LeagueSeasonAdvance.begin(season)):
			return false
		LeagueBusy.run_to_end(screen)
		await _frames(4)
		return screen.mode == LeagueScreen.MODE_REPORT

	func _pose_match_report_stories() -> void:
		var screen: LeagueScreen = league.screen
		var season := _active_season()
		if screen == null or season == null:
			return
		var budget := [0]
		var attempts := 0
		while attempts < 24 and int(budget[0]) < 80:
			if not _headline_day_ready(season):
				if not _advance_to_headline_day(season, budget):
					break
			budget[0] = int(budget[0]) + 1
			if await _settle_matchday_roundup(season, screen):
				var roundup: Array = screen.state.roundup
				var stories := MatchStorylines.roundup(roundup)
				if not (stories.get("headlines", []) as Array).is_empty():
					await _frames(3)
					return
			if str(season.save.status()) == "complete":
				break
			screen.pages.land_hub()
			await _frames(2)
			attempts += 1
		print("POSE match-report-stories skipped (no storyline roundup)")

	func _pose_match_hud_active() -> void:
		var eng = scene.engine
		if eng != null:
			eng.half = 2
			eng.clock = 5585.0
			if eng.manager != null:
				MatchManagerTactics.apply(eng.manager, 0,
					{"opposition": {"press": "high", "marking": "man"}, "line_delta": 0.05},
					"chasing")
				MatchManagerTactics.apply(eng.manager, 1,
					{"opposition": {"press": "standard", "marking": "zonal"},
						"press_delta": -0.05}, "fatigue")
		if scene.hud != null:
			if scene.hud.ticker != null:
				var t = scene.hud.ticker
				t.label = "ADDED TIME"
				t.text = "Manchester United hold on as added time ticks away."
				t.minute = 90
				t.hold = 99.0
				t.ev_id = 9002
				t.last_clock = 5585.0
			scene.hud.set_hud_visible(true, true)
			scene.hud.open_dugout()
			scene.hud.slide = 1.0
			scene.hud.queue_redraw()

	func _cleanup_subpose(sub_id: String) -> void:
		match sub_id:
			"league-hub-banner":
				var season := _active_season()
				if season != null and season.save != null:
					CustomClubLoadCheck.dismiss(season.save)
				if league.screen != null:
					league.screen.refresh()
				await _frames(2)
			"league-hub-drawer":
				if league.screen != null:
					league.screen.panel.close()
					league.screen.panel.settle()
					league.screen.refresh()
				await _frames(2)
			"league-hub-modal":
				if league.screen != null and league.screen.input != null:
					league.screen.input.watch_confirm.clear()
					league.screen.refresh()
				await _frames(2)
			"match-hud-active":
				if scene.hud != null:
					if scene.hud.dugout != null:
						scene.hud.dugout.dismiss()
					scene.hud.set_hud_visible(true, true)
					scene.hud.slide = 1.0
					if scene.hud.ticker != null:
						scene.hud.ticker.hold = 0.0
					scene.hud.queue_redraw()
				if scene.engine != null:
					scene.engine.half = 2
					scene.engine.clock = 63.0 * 60.0
				_freeze_match_pose()

	func _subpose_player(mode: String) -> String:
		var previous := Prefs.load_attrs()
		Prefs.save_attrs(mode)
		scene.wiki_host.open_page(WikiModel.PLAYER, TestSquad.id_of(AUDIT_CLUB, AUDIT_PLAYER))
		await _frames(4)
		_scroll_wiki_section("ATTRIBUTES")
		await _frames(3)
		return previous

	func _scroll_wiki_section(section: String) -> void:
		var screen = scene.wiki_host.screen
		if screen == null or screen.body == null:
			return
		for row in screen.body.rows():
			if str(row.get("k", "")) != "section":
				continue
			if str(row.get("text", "")) != section:
				continue
			screen.body.scroll_to(maxf((row["rect"] as Rect2).position.y - 60.0, 0.0))
			return

	func _catalogue_shot(screen_id: String) -> void:
		if not _needed(screen_id):
			return
		var saved_png := false
		for raw in audit_viewports:
			audit_viewport = str(raw)
			await _apply_audit_viewport()
			_freeze_match_pose()
			_freeze_backdrop()
			scene.overlay.sync_type_density()
			await _frames(5)
			_freeze_match_pose()
			if not audit_only and not saved_png:
				RenderingServer.force_draw(false)
				var tex: ViewportTexture = scene.get_viewport().get_texture()
				if tex == null:
					print("SHOT %s skipped (no renderer)" % screen_id)
				else:
					var img: Image = tex.get_image()
					if img == null:
						print("SHOT %s skipped (no image)" % screen_id)
					else:
						var path := "%s/%s.png" % [OUT_DIR, screen_id]
						img.save_png(path)
						print("SHOT %-18s %s density=%.2f path=%s" % [
							screen_id, str(img.get_size()), root.oversampling_override, path])
				saved_png = true
			if audit_geometry:
				await _audit_screen_geometry(screen_id)
		audit_viewport = str(audit_viewports[0])
		await _apply_audit_viewport()
		await _frames(1)

	func _active_ui_root() -> Control:
		if scene.menus != null:
			if scene.menus.league_active() or scene.menus.league_holding():
				return scene.menus.league.screen
			if scene.menus.shell != null and scene.menus.shell.active():
				return scene.menus.shell
		if scene.wiki_host != null and scene.wiki_host.is_open():
			return scene.wiki_host.screen
		if scene.prematch != null and scene.prematch.is_open():
			return scene.prematch.screen
		if scene.select_open and scene.selector is Control:
			return scene.selector
		return scene.hud as Control if scene.hud is Control else null

	func _refresh_active_ui() -> void:
		var ctrl := _active_ui_root()
		if ctrl != null and ctrl.has_method("refresh"):
			ctrl.refresh()

	func _replay_target(parent_target: String) -> String:
		if parent_target == "":
			return ""
		if _catalogue_ids.is_empty() or _catalogue_ids.has(parent_target):
			return parent_target
		return ""

	func _is_gating_spatial(f: Dictionary) -> bool:
		if GEOMETRY_AUDIT_EXEMPTIONS.has(str(f.get("rule", ""))):
			return false
		var vp := str(f.get("viewport", audit_viewport))
		if _baseline_keys.has("%s|%s" % [vp, UiRobotAudit.finding_key(f)]):
			return false
		return UiRobotAuditReport.has_bounds(f)

	func _viewport_image() -> Image:
		if scene == null or DisplayServer.get_name() == "headless":
			return null
		var vp: Viewport = scene.get_viewport()
		if vp == null:
			return null
		RenderingServer.force_draw(false)
		var tex: ViewportTexture = vp.get_texture()
		if tex == null:
			return null
		var img: Image = tex.get_image()
		if img == null or img.is_empty():
			return null
		return img

	func _capture_pass_crops(findings: Array, density_tag: String, design_vp: Vector2) -> void:
		if _crops == null or findings.is_empty():
			return
		var gating: Array = []
		for raw in findings:
			if not (raw is Dictionary):
				continue
			var f: Dictionary = raw
			if _is_gating_spatial(f):
				gating.append(f)
		if gating.is_empty():
			return
		if _crops.saved_count >= UiRobotAuditCrop.MAX_CROPS_PER_RUN:
			_crops.note_cap()
			return
		var img := _viewport_image()
		if img == null:
			return
		_crops.apply_findings(img, density_tag, gating, design_vp)

	func _append_geom_findings(list: Array, density_tag: String, parent_target: String) -> void:
		var viewport_size := "%dx%d" % [int(root.size.x), int(root.size.y)]
		var replay_target := _replay_target(parent_target)
		for f in list:
			if not (f is Dictionary):
				continue
			var row: Dictionary = (f as Dictionary).duplicate()
			UiRobotAuditReport.stamp_catalogue(row, audit_viewport, viewport_size, density_tag,
				replay_target, audit_baseline)
			_geom_findings.append(row)

	func _geometry_rule_findings(screen_id: String, ctrl: Control,
			surface: StringName = &"chrome") -> Array:
		var out: Array = []
		out.append_array(UiRobotAudit.check_label_containment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_row_containment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_label_border_crowded(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_label_box_overflow(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_font_metrics(screen_id, ctrl, surface))
		out.append_array(UiRobotAudit.check_clipped_labels(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_scroll_end_gap(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_track_alignment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_column_alignment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_global_overlaps(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_outer_margins(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_band_clearance(screen_id, ctrl))
		out.append_array(_wizard_band_findings(screen_id))
		return out

	func _sweep_rule_findings(screen_id: String, ctrl: Control) -> Array:
		var out: Array = []
		out.append_array(UiRobotAudit.check_label_containment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_row_containment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_label_border_crowded(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_label_box_overflow(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_clipped_labels(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_track_alignment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_column_alignment(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_global_overlaps(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_outer_margins(screen_id, ctrl))
		out.append_array(UiRobotAudit.check_band_clearance(screen_id, ctrl))
		return out

	func _audit_screen_geometry(screen_id: String, parent_id: String = "") -> void:
		var ctrl := _active_ui_root()
		var type_id := screen_id
		if parent_id != "" and UiRobotAudit.is_typography_exempt(parent_id):
			type_id = parent_id
		var match_screen := screen_id.begins_with("match-hud")
		var surface: StringName = &"hud" if match_screen else &"chrome"
		var parent_target := parent_id if parent_id != "" else screen_id
		var design_vp := _design_vp_for(match_screen)
		var prev_audit := UiTypography.audit_enabled()
		UiTypography.set_audit(true)
		UiTypography.clear_records()
		await _frames(1)
		RenderingServer.force_draw(false)
		var tag := "1x" if audit_viewport == "desktop" else audit_viewport
		if ctrl != null:
			_geom_checked += 1
		var pass_findings: Array = []
		pass_findings.append_array(UiRobotAudit.check_typography(type_id, ctrl, surface))
		pass_findings.append_array(UiRobotAudit.check_typography_records(type_id,
			Rect2(Vector2.ZERO, design_vp), surface))
		if ctrl != null:
			pass_findings.append_array(_geometry_rule_findings(screen_id, ctrl, surface))
			_capture_pass_crops(pass_findings, tag, design_vp)
			_append_geom_findings(pass_findings, tag, parent_target)
			var capture_stop := func(stop_findings: Array) -> void:
				_capture_pass_crops(stop_findings, tag, design_vp)
			var swept := await UiRobotAuditScroll.sweep(screen_id, ctrl,
				func() -> Array: return _sweep_rule_findings(screen_id, ctrl), capture_stop)
			_append_geom_findings(swept, tag, parent_target)
		else:
			_capture_pass_crops(pass_findings, tag, design_vp)
			_append_geom_findings(pass_findings, tag, parent_target)
		if audit_viewport != "desktop":
			UiTypography.set_audit(prev_audit)
			return
		ChromeDensity.sync(1.0, null, 2.0, 1.0)
		_refresh_active_ui()
		await _frames(2)
		UiTypography.clear_records()
		RenderingServer.force_draw(false)
		ctrl = _active_ui_root()
		design_vp = _design_vp_for(match_screen)
		var retina_findings: Array = []
		retina_findings.append_array(UiRobotAudit.check_typography(type_id, ctrl, surface))
		retina_findings.append_array(UiRobotAudit.check_typography_records(type_id,
			Rect2(Vector2.ZERO, design_vp), surface))
		if ctrl != null:
			retina_findings.append_array(_geometry_rule_findings(screen_id, ctrl, surface))
			_capture_pass_crops(retina_findings, "2x_retina", design_vp)
			_append_geom_findings(retina_findings, "2x_retina", parent_target)
			var capture_retina := func(stop_findings: Array) -> void:
				_capture_pass_crops(stop_findings, "2x_retina", design_vp)
			var swept_retina := await UiRobotAuditScroll.sweep(screen_id, ctrl,
				func() -> Array: return _sweep_rule_findings(screen_id, ctrl), capture_retina)
			_append_geom_findings(swept_retina, "2x_retina", parent_target)
		else:
			_capture_pass_crops(retina_findings, "2x_retina", design_vp)
			_append_geom_findings(retina_findings, "2x_retina", parent_target)
		scene._sync_overlay_scale()
		_refresh_active_ui()
		await _frames(1)
		UiTypography.set_audit(prev_audit)

	func _design_vp_for(hud: bool) -> Vector2:
		var vp: Vector2 = scene.get_viewport_rect().size
		var scale := maxf(float(scene.hud_scale if hud else scene.chrome_scale), 0.001)
		return vp / scale

	func _wizard_band_findings(screen_id: String) -> Array:
		if scene.menus == null or scene.menus.shell == null:
			return []
		var wizard: Control = null
		if screen_id == "custom-club-editor":
			wizard = scene.menus.shell.wizard
		elif screen_id == "custom-competition-editor":
			wizard = scene.menus.shell.comp_wizard
		if wizard == null:
			return []
		return UiRobotAudit.check_wizard_band_clearance(screen_id, wizard)

	func _await_pitch() -> void:
		var pitch: Node = scene.get("pitch")
		if pitch == null:
			return
		var noise: NoiseTexture2D = pitch.get("grass_noise")
		if noise == null:
			return
		while noise.get_image().is_empty():
			await process_frame

	func _freeze_backdrop() -> void:
		var shell: AppShell = scene.menus.shell
		if shell == null:
			return
		shell.set_process(false)
		shell.motion = 0.0
		scene.set_process(false)
		if scene.actors != null:
			scene.actors.set_process(false)
		if shell.backdrop != null:
			shell.backdrop.settle(shell.screen, shell.prev_screen, shell.stills, 0.0,
				shell.scrim, shell.design_vp())

class competition_editor_shots extends "res://tools/shots/scenario.gd":

	## The custom competition builder (#2419) on the desktop window, then on a
	## 411x914 and a 400x820 portrait phone with touch: the example Border League on Basics,
	## Link, Format, Pro/Rel, Clubs and Review, then a fresh cup on its round builder.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=competition_editor_shots


	const STEPS := ["Basics", "Link", "Format", "Pro/Rel", "Clubs", "Review"]

	func _initialize() -> void:
		boot()
		await _frames(3)
		CustomCompetitionStore.dir = "user://shots_comp_editor"
		CustomClubStore.dir = "user://shots_comp_editor_clubs"
		CustomClubStore.write(JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_club_example.json")))
		var example: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/custom_competition_example.json"))
		CustomCompetitionStore.write(example)
		scene.menus.close()
		scene.menus.open_menu()
		var flow: CustomCompetitionWizardFlow = scene.menus.shell.comps_flow.editor
		for tag in ["desktop", "phone", "phone400"]:
			if tag != "desktop":
				var size := Vector2i(411, 914) if tag == "phone" else Vector2i(400, 820)
				root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
				root.size = size
				DisplayServer.window_set_size(size)
				scene.touch = true
				scene.dev.ui_scale = 1.0
				scene._sync_overlay_scale()
				await _frames(5)
			flow.open_edit(str(example["id"]))
			for name in STEPS:
				flow.press("step:%d" % flow.draft.steps().find(name))
				await _shot("issue2419_%s_%s" % [str(name).to_lower().replace("/", ""), tag], 3)
			flow.discard()
			flow.open_new()
			flow.press("act:kind=cup")
			flow.press("step:2")
			await _shot("issue2419_cup_format_%s" % tag, 3)
			flow.discard()
		scene.menus.close()
		CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
		quit()


class ux_desktop_shots extends "res://tools/shots/scenario.gd":

	## The desktop poses the ux-vlm gate asks for on this PR: one 1600x900 frame per
	## screen these fixes touch — the match HUD (the speed door, #265), the fixture
	## picker (the chips and heading, #266), the league hub (the drawer plate, #273)
	## and the encyclopedia's league page (the row pitch, #274).
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=ux_desktop_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		# ---- match-hud
		scene.menus.close()
		scene.hud_layer.visible = true
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")
			await _frames(2)
		scene.paused = false
		scene.set_process(false)
		scene.engine.clock = 63.0 * 60.0
		scene.engine.score[0] = 2
		scene.engine.score[1] = 1
		scene.match_time = 14.0
		scene.view.set_mode("highlights")
		scene.fast_mode = true
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _shot("ux265_match_hud_desktop", 4)
		# ---- fixture-picker
		scene.open_select(true)
		await _frames(2)
		await _shot("ux266_fixture_picker_desktop", 4)
		scene.fixture.close()
		await _frames(2)
		# ---- league-hub, with the season's drawer out
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("UX Desktop Evidence", "generated", "fixture_days", 2026)
		if season != null:
			league.show_season(season)
			await _frames(2)
			await _shot("ux273_league_hub_desktop", 4)
			league.screen.panel.open()
			league.screen.panel.settle()
			league.screen.refresh()
			await _frames(2)
			await _shot("ux273_league_hub_drawer_desktop", 4)
			league.detach_season()
			league.close()
			await _frames(2)
		# ---- encyclopedia
		scene.menus.close()
		await _frames(2)
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(3)
		await _shot("ux274_encyclopedia_desktop", 4)
		scene.wiki_host.close()
		await _frames(2)
		print("EXIT vp=%s" % scene.get_viewport().get_visible_rect().size)
		quit()


class dugout_shots extends "res://tools/shots/scenario.gd":

	const OUT := "res://shots"
	const PHONE := Vector2i(913, 411)

	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1600, 900)
		boot()
		await _frames(4)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		await _frames(4)
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")
			await _frames(3)
		scene.set_process(false)
		var eng = scene.engine
		eng.phase = "play"
		eng.half = 2
		eng.clock = 63.0 * 60.0
		eng.score[0] = 1
		eng.score[1] = 1
		MatchManagerTactics.apply(eng.manager, 0,
			{"opposition": {"press": "high", "marking": "man"}, "line_delta": 0.05}, "chasing")
		MatchManagerTactics.apply(eng.manager, 1,
			{"opposition": {"press": "standard", "marking": "zonal"}, "press_delta": -0.05}, "fatigue")
		scene.hud.open_dugout()
		scene.hud.queue_redraw()
		await _frames(6)
		for t in range(2):
			print("BOARD %d %s" % [t, str(HudDugout.board_lines(eng, t))])
		print("FEED %s" % str(HudDugout.feed_rows(eng)))
		print("GEOMETRY desktop window=%s controls=%s" % [
			str(HudDugout.rect(scene.get_viewport_rect().size / scene.hud_scale, scene.hud.touch)),
			str(HudControlsPage.rect(scene.get_viewport_rect().size / scene.hud_scale, scene.hud.touch))])
		await _shot_to("dugout_desktop", OUT, 8)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = PHONE * 2
		DisplayServer.window_set_size(PHONE * 2)
		scene.hud_scale = 2.0
		scene.hud.ui_scale = 2.0
		scene.hud.touch = true
		scene.hud_layer.transform = Transform2D.IDENTITY.scaled(Vector2(2, 2))
		scene.hud.queue_redraw()
		await _frames(6)
		print("GEOMETRY phone window=%s controls=%s" % [
			str(HudDugout.rect(scene.get_viewport_rect().size / 2.0, true)),
			str(HudControlsPage.rect(scene.get_viewport_rect().size / 2.0, true))])
		await _shot_to("dugout_phone", OUT, 8)
		print("EXIT")
		quit()
