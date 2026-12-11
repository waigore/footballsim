extends RefCounted

## wizard shot scenarios: the former per-theme drivers, one inner class
## each. `run.gd --theme <id>` instantiates `<id>` and awaits `_initialize`.


class new_league_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the New League sheet on a short viewport (#372, #1307).
	##
	## Boots the real game scene, opens NEW LEAGUE, and shoots the sheet at the
	## handset design space before and after a drag, then at a desktop window:
	##
	##   * `n372_new_league_phone` — CREATE SEASON in the header's top-right corner,
	##     the league list scrolling under it,
	##   * `n372_new_league_phone_scrolled` — the last country groups,
	##   * `n372_new_league_short` — the same at a 360-unit sheet,
	##   * `n372_new_league_desktop` — the whole form in the flow, same header door.
	##
	## Each pose prints the geometry it shot, so the numbers are checked as well as
	## the pixels. Writes a PNG per pose into `res://shots/`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=new_league_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.league.open_wizard()
		await _frames(3)
		await _phone()
		_print_sheet("phone")
		await _shot("n372_new_league_phone", 4)
		var screen = scene.menus.league.screen
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(2)
		await _shot("n372_new_league_phone_scrolled", 4)
		await _short()
		screen.body.scroll_to(0.0)
		await _frames(2)
		_print_sheet("short")
		await _shot("n372_new_league_short", 4)
		await _desktop()
		screen.body.scroll_to(0.0)
		await _frames(2)
		_print_sheet("desktop")
		await _shot("n372_new_league_desktop", 4)
		print("EXIT vp=%s" % scene.get_viewport().get_visible_rect().size)
		quit()

	func _print_sheet(label: String) -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var parts: Array = []
		for item in screen.buttons:
			var id := str(item["id"])
			if id != "create" and id != "back" and not id.begins_with("wleague:"):
				continue
			var rect: Rect2 = item["rect"]
			parts.append("%s=%.0fx%.0f@%.0f,%.0f" % [id, rect.size.x, rect.size.y, rect.position.x, rect.position.y])
		print("NEWLEAGUE %s vp=%s body=%s scroll=%.1f max=%.1f cue=%s pinned=%d %s" % [label, str(vp),
			str(Rect2(screen.body.position, screen.body.size)), screen.body.scroll,
			screen.body.max_scroll(), str(screen.body.more_below()), screen.body.pinned.size(),
			_doors_line(parts)])

	func _doors_line(parts: Array) -> String:
		if parts.size() > 8:
			parts = parts.slice(0, 5) + ["…"] + parts.slice(parts.size() - 2)
		return " ".join(PackedStringArray(parts))

	func _phone() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = true
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene._sync_overlay_scale()
		await _refresh()

	func _short() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = true
		scene.dev.ui_scale = maxf(vp.y / 360.0, 1.0)
		scene._sync_overlay_scale()
		await _refresh()

	func _desktop() -> void:
		scene.dev.ui_scale = 0.0
		scene.touch = false
		scene._sync_overlay_scale()
		await _refresh()

	func _refresh() -> void:
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.search.load_prefs()
			league.screen.refresh()
		await _frames(2)

class new_league_bar_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #899: the New League pinned bar.
	##
	## Boots the real game scene, opens NEW LEAGUE, and shoots the sheet unscrolled
	## and scrolled at a desktop window, printing every visible row the scrolling
	## board paints inside the pinned bar band.
	##
	##   xvfb-run -a godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=new_league_bar_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.league.open_wizard()
		await _refresh()
		_report("top")
		await _shot("n899_new_league_top", 4)
		var screen = scene.menus.league.screen
		screen.body.scroll_to(minf(400.0, screen.body.max_scroll()))
		await _frames(2)
		_report("scrolled")
		await _shot("n899_new_league_scrolled", 4)
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(2)
		_report("bottom")
		await _shot("n899_new_league_bottom", 4)
		await _phone()
		_report("phone")
		await _shot("n899_new_league_phone", 4)
		await _phone_bottom()
		await _shot("n899_new_league_phone_bottom", 4)
		print("EXIT vp=%s" % scene.get_viewport().get_visible_rect().size)
		quit()

	func _phone() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene.touch = true
		scene._sync_overlay_scale()
		await _refresh()
		scene.menus.league.screen.body.scroll_to(0.0)
		await _frames(2)

	func _phone_bottom() -> void:
		var body: LeagueBody = scene.menus.league.screen.body
		body.scroll_to(body.max_scroll())
		await _frames(2)

	func _report(label: String) -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var body: LeagueBody = screen.body
		var bar := vp.y - body.position.y - body.size.y
		var layer: Control = body.content_layer
		var stray: Array = []
		if layer != null:
			for node in layer.get_children():
				var panel := node as Control
				if panel == null or not panel.visible or panel.size.y <= 0.0:
					continue
				var at: Vector2 = panel.position + layer.position + body.position
				if at.y + panel.size.y <= 0.0:
					continue
				if at.y >= vp.y - bar - 0.5:
					stray.append("%s@%.0f,%.0f" % [panel.name, at.x, at.y])
		print("N899 %s vp=%s body=%s bar=%.0f scroll=%.0f pinned=%d layer_strays=%d %s" % [
			label, str(vp), str(Rect2(body.position, body.size)), bar, body.scroll,
			body.pinned.size(), stray.size(), ",".join(PackedStringArray(stray.slice(0, 6)))])
		var rows: Array = []
		for item in screen.buttons:
			var id := str(item["id"])
			if not id.begins_with("wleague:"):
				continue
			var rect: Rect2 = item["rect"]
			rows.append("%s@%.0f..%.0f" % [id.substr(8), rect.position.y, rect.end.y])
		print("N899 %s leagues %s" % [label, ",".join(PackedStringArray(rows))])
		var board: StartBoard = screen.sheets.start.wizard_board
		var shown := 0
		for node in board._choices:
			if (node as Control).visible:
				shown += 1
		var loose := 0
		for node in board._buttons:
			if (node as Control).visible:
				loose += 1
		print("N899 %s board_choices=%d board_buttons=%d items=%s" % [label, shown, loose,
			str(screen.buttons.size())])

	func _refresh() -> void:
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.refresh()
		await _frames(2)

class new_league_region_shots extends "res://tools/shots/scenario.gd":


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.league.open_wizard()
		await _refresh()
		_report("desktop")
		await _shot("n1027_wizard_desktop", 4)
		scene.menus.league.screen.sheets.start.wizard_layout(scene.menus.league.screen.design_vp(),
			scene.menus.league.screen.current_view())
		LeagueDoors.press(scene.menus.league.screen, "wfloor:England")
		await _frames(3)
		_report("list")
		await _shot("n1027_wizard_list_open", 4)
		LeagueDoors.press(scene.menus.league.screen, "wlist:close")
		await _frames(2)
		await _phone()
		_report("phone")
		await _shot("n1027_wizard_phone", 4)
		await _phone_list()
		_report("phone_list")
		await _shot("n1027_wizard_phone_list", 4)
		print("EXIT vp=%s" % scene.get_viewport().get_visible_rect().size)
		quit()

	func _phone() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene.touch = true
		scene._sync_overlay_scale()
		await _refresh()
		scene.menus.league.screen.body.scroll_to(0.0)
		await _frames(2)

	func _phone_list() -> void:
		LeagueDoors.press(scene.menus.league.screen, "wfloor:England")
		await _frames(3)

	func _report(label: String) -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var body: LeagueBody = screen.body
		var parts: Array = []
		for item in screen.buttons:
			var id := str(item["id"])
			if id == "" or not (id.begins_with("wfloor:") or id.begins_with("wcups:")
					or id.begins_with("wpick:") or id == "wuefa" or id == "create"):
				continue
			var rect: Rect2 = item["rect"]
			parts.append("%s=%.0fx%.0f@%.0f,%.0f%s" % [id, rect.size.x, rect.size.y,
				rect.position.x, rect.position.y, " D" if bool(item.get("disabled", false)) else ""])
		print("N1027 %s vp=%s body=%s scroll=%.1f pinned=%d list=%s %s" % [label, str(vp),
			str(Rect2(body.position, body.size)), body.scroll, body.pinned.size(),
			str(screen.pinned.list_open()), " ".join(PackedStringArray(parts))])

	func _refresh() -> void:
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.refresh()
		await _frames(2)

class wizard_name_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the New League name field opening blank (DR-20261128-11).
	##
	## Boots the real game scene, opens NEW LEAGUE and shoots the sheet with its
	## hint, then with a name the player typed, then on a handset; finally creates a
	## season from an untouched form and shoots the hub, which is the catalogue
	## screen the diff maps to. Writes a PNG per pose into `res://shots/`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=wizard_name_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _refresh()
		_print_field("hint")
		await _shot("wiz_name_hint_desktop", 4)
		var screen = league.screen
		for ch in ["w", "i", "n", "t", "e", "r", " ", "l", "e", "a", "g", "u", "e"]:
			screen.text_key(0, ch.unicode_at(0))
		await _refresh()
		_print_field("typed")
		await _shot("wiz_name_typed_desktop", 4)
		screen.click("name")
		await _refresh()
		screen.state.wizard["name"] = ""
		await _refresh()
		await _phone()
		_print_field("phone")
		await _shot("wiz_name_hint_phone", 4)
		await _desktop()
		screen.state.wizard["name"] = "Wizard Shot %d" % Time.get_ticks_msec()
		screen.focus.blur()
		await _refresh()
		screen.click("create")
		await _frames(4)
		var season: LeagueSeason = LeagueSeason.active
		if season != null:
			league.show_season(season)
		await _refresh()
		print("WIZARD create name=[%s] slug=[%s]" % [
			"" if season == null else str(season.save.name()),
			"" if season == null else str(season.save.slug)])
		await _shot("league_hub_desktop", 4)
		print("WIZARD done vp=%s" % scene.get_viewport().get_visible_rect().size)
		quit()

	func _print_field(label: String) -> void:
		var screen = scene.menus.league.screen
		var rect := LeagueFieldFocus.field_rect(screen, LeagueFieldFocus.WIZARD)
		var typed := str(screen.state.wizard.get("name", ""))
		print("WIZARD %s vp=%s field=%.0fx%.0f@%.0f,%.0f held=[%s] saves_as=[%s]" % [label,
			str(screen.design_vp()), rect.size.x, rect.size.y, rect.position.x, rect.position.y,
			typed, LeagueStartSheet.save_name(typed)])

	func _phone() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene.touch = true
		scene._sync_overlay_scale()
		await _refresh()

	func _desktop() -> void:
		scene.dev.ui_scale = 0.0
		scene.touch = false
		scene._sync_overlay_scale()
		await _refresh()

	func _refresh() -> void:
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.refresh()
		await _frames(2)

class theme_shots extends "res://tools/shots/scenario.gd":

	## One 1600x900 frame per player-facing surface the shared Theme touches, for
	## the ux-vlm gate: the menu shell, settings, the quit confirm, the fixture
	## picker, the pre-match briefing, the league hub and table, the encyclopedia
	## and the broadcast HUD.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=theme_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.set_process(false)
		# ---- main menu
		scene.menus.open_menu()
		await _shot("ui512_main_menu_desktop", 4)
		# ---- settings
		scene.menus.open_settings()
		await _shot("ui512_settings_desktop", 4)
		# ---- quit confirm
		scene.menus.ask_quit()
		await _shot("ui512_quit_confirm_desktop", 4)
		scene.menus.shell.nav.cancel_confirm()
		await _frames(2)
		# ---- fixture picker
		scene.menus.close()
		scene.open_select(true)
		await _frames(2)
		await _shot("ui512_fixture_picker_desktop", 4)
		scene.fixture.close()
		await _frames(2)
		# ---- pre-match briefing
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		await _frames(3)
		if scene.prematch != null and scene.prematch.is_open():
			await _shot("ui512_pre_match_desktop", 4)
			scene.prematch.close()
			await _frames(2)
		# ---- league hub
		if scene.arena != null:
			scene.arena.visible = false
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("UI 512 Theme Evidence", "generated", "fixture_days", 2026)
		if season != null:
			league.show_season(season)
			await _frames(2)
			await _shot("ui512_league_hub_desktop", 4)
			# ---- league table
			LeagueDoors.open_table(league.screen)
			await _frames(2)
			await _shot("ui512_league_table_desktop", 4)
			# ---- league calendar
			league.screen.mode = LeagueScreen.MODE_CALENDAR
			league.screen.refresh()
			await _frames(2)
			await _shot("ui512_league_calendar_desktop", 4)
			league.detach_season()
			league.close()
			await _frames(2)
		# ---- encyclopedia
		scene.menus.close()
		await _frames(2)
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(3)
		await _shot("ui512_encyclopedia_desktop", 4)
		scene.wiki_host.close()
		await _frames(2)
		# ---- broadcast HUD
		if scene.arena != null:
			scene.arena.visible = true
		scene.hud_layer.visible = true
		scene.paused = false
		scene.engine.clock = 63.0 * 60.0
		scene.engine.score[0] = 2
		scene.engine.score[1] = 1
		scene.match_time = 14.0
		scene.view.set_mode("highlights")
		scene.hud.set_hud_visible(true, true)
		scene.hud.queue_redraw()
		await _shot("ui512_match_hud_desktop", 4)
		# ---- broadcast HUD hidden
		scene.hud.set_hud_visible(false, true)
		var toggle: Rect2 = HudLayout.hud_toggle_rect(scene.hud.design_vp(), scene.hud.touch)
		scene.hud.mouse = toggle.get_center()
		scene.hud.queue_redraw()
		await _frames(40)
		scene.paused = true
		scene.hud.queue_redraw()
		await _shot("ui512_match_hud_hidden_desktop", 4)
		print("EXIT vp=%s" % scene.get_viewport().get_visible_rect().size)
		quit()

class nav_door_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the phone's drawer door (#371).
	##
	## Boots the real game scene, opens a generated season and shoots the hub, the
	## table and the calendar with the drawer door in its header lane, printing for
	## each pose the home of the door, what answers a press on it, and how many body
	## rows sit under it (must be none).
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=nav_door_shots --design=913x411 --scale=2 --touch=1
	##   godot --path . --script res://tools/shots/run.gd -- --theme=nav_door_shots --design=411x914 --scale=2 --touch=1


	const SEED := 3710


	var design := Vector2i(913, 411)
	var scale := 2
	var touch := true

	func _initialize() -> void:
		_parse_args()
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Door Evidence", "generated", "fixture_days", SEED)
		if season == null:
			print("EXIT no season")
			quit()
			return
		season.advance()
		league.show_season(season)
		_pose(league)
		for pair in [["nav:fixtures", "hub"], ["nav:table", "table"], ["nav:calendar", "calendar"]]:
			league.screen.click(str(pair[0]))
			league.screen.panel.close()
			league.screen.panel.settle()
			league.screen.refresh()
			await _frames(2)
			_report(league.screen, str(pair[1]))
			await _shot("nav_door_%s_%s" % [str(pair[1]), str(design.x)])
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

	func _pose(league: LeagueHost) -> void:
		var factor := float(scale)
		scene.chrome_scale = factor
		league.layer.transform = Transform2D.IDENTITY.scaled(Vector2(factor, factor))
		league.screen.ui_scale = factor
		league.screen.touch = touch
		league.screen.refresh()

	func _report(screen, pose: String) -> void:
		var vp: Vector2 = screen.design_vp()
		var door: Rect2 = screen.panel.tab_rect(vp)
		var cont: Rect2 = LeagueExtra.primary_rect(vp, 140.0, screen.touch)
		var band := LeagueExtra.header_band(vp, UiChrome.fonts()["bold"], "Today's Fixtures",
			"", cont.size.x + 12.0, false, screen.touch)
		var crossing := 0
		for item in screen.body.doors():
			var r: Rect2 = item["rect"]
			if Rect2(r.position + screen.body.position, r.size).intersects(door.grow(-0.5)):
				crossing += 1
		print("POSE %s vp=%s door=%s press=%s rows_under=%d title=%s" % [pose, str(vp), str(door),
			screen.button_at(door.get_center()), crossing, str(band["title"])])

class tap_target_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the phone's tap targets (#369).
	##
	## Boots the real game scene and shoots, in the handset design space, the
	## controls a thumb has to hit to choose and run a match:
	##
	##   * the fixture picker's league chips and ALLOW DRAW / EXTRA TIME & PENS,
	##   * the league hub's fixture rows, their AUTO / WATCH doors and SUGGEST
	##     WATCHES,
	##   * the pre-match briefing's BACK and KICK OFF,
	##   * the encyclopedia's BACK and close doors,
	##   * the Stats chips and month stepper, the calendar's day cells and month
	##     doors, the Teams of Interest rows and REMOVE, and the New League toggles.
	##
	## Each pose prints the geometry it shot, so the numbers are checked as well as
	## the pixels. Writes a PNG per pose into `res://shots/`.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=tap_target_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		await _frames(2)
		print("WINDOW vp=%s hud=%.2f chrome=%.2f touch=%s" % [str(scene.get_viewport_rect().size),
			scene.hud_scale, scene.chrome_scale, str(scene.touch)])
		await _picker()
		await _hub()
		await _briefing()
		await _wiki()
		print("EXIT touch=%s scale=%.2f" % [str(scene.touch), scene.hud_scale])
		quit()

	func _picker() -> void:
		await _phone()
		scene.open_select(true)
		await _frames(2)
		await _shot("tap369_picker_411", 4)
		_print_picker("411")
		await _short()
		await _frames(2)
		await _shot("tap369_picker_360", 4)
		_print_picker("360")
		await _desktop()
		scene.selector.click("back")
		await _frames(2)

	func _hub() -> void:
		var league: LeagueHost = scene.menus.league
		await _phone()
		var season := LeagueSeason.create("Tap Target Evidence", "generated", "fixture_days", 2026)
		if season == null:
			print("HUB no season")
			return
		league.show_season(season)
		await _frames(3)
		league.screen.refresh()
		await _frames(2)
		await _shot("tap369_hub_411", 4)
		_print_hub("411")
		await _short()
		league.screen.refresh()
		await _frames(2)
		await _shot("tap369_hub_360", 4)
		_print_hub("360")
		await _extra(league)
		await _desktop()
		league.detach_season()
		league.close()
		await _frames(2)

	func _briefing() -> void:
		await _phone()
		scene.open_select(true)
		await _frames(2)
		scene.selector.click("confirm")
		await _frames(3)
		await _shot("tap369_briefing_411", 4)
		var screen = scene.prematch.screen
		if screen != null and screen.is_open():
			var lay: Dictionary = screen.layout(screen.design_vp())
			var parts: Array = []
			for b in lay["buttons"]:
				parts.append("%s=%s" % [str(b["id"]), str(b["rect"])])
			print("BRIEFING %s" % " ".join(PackedStringArray(parts)))
			screen.click("back")
		await _frames(2)
		scene.selector.click("back")
		await _desktop()
		await _frames(2)

	func _wiki() -> void:
		scene.menus.close()
		await _frames(2)
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(3)
		await _phone()
		await _shot("tap369_wiki_411", 4)
		var f: float = 0.0
		var c: float = 0.0
		for b in scene.wiki_host.screen.buttons:
			if str(b["id"]) == "back":
				f = (b["rect"] as Rect2).size.y
			elif str(b["id"]) == "close":
				c = (b["rect"] as Rect2).size.y
		print("WIKI back_h=%.1f close_h=%.1f vp=%s" % [f, c, str(scene.wiki_host.screen.design_vp())])
		scene.wiki_host.close()
		await _desktop()
		await _frames(2)

	func _print_picker(label: String) -> void:
		var picker = scene.selector
		var vp: Vector2 = picker.design_vp()
		var heights: Array = []
		for b in picker.buttons:
			var id := str(b["id"])
			if id.begins_with("league:") or id.begins_with("win:"):
				heights.append("%s=%.1f" % [id, (b["rect"] as Rect2).size.y])
		var band: Rect2 = LeagueChromePicker.picker_chips_band(vp, true)
		print("PICKER %s vp=%s chips=%s band=%s" % [label, str(vp),
			" ".join(PackedStringArray(heights)), str(band)])

	func _print_hub(label: String) -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var rows: Array = []
		for b in screen.buttons:
			if (b["rect"] as Rect2).size.y > 0.0 and str(b["id"]).begins_with("fixture:"):
				rows.append("%s=%.1f" % [str(b["id"]), (b["rect"] as Rect2).size.y])
		var chips: Array = []
		for b in screen.buttons:
			if str(b["id"]).begins_with("toggle:"):
				chips.append("%.1f" % (b["rect"] as Rect2).size.y)
		print("HUB %s vp=%s mode=%s rows=%s toggles=%s" % [label, str(vp), screen.mode,
			" ".join(PackedStringArray(rows.slice(0, 2))),
			" ".join(PackedStringArray(chips.slice(0, 2)))])

	func _extra(league: LeagueHost) -> void:
		var screen = league.screen
		screen.mode = LeagueScreen.MODE_STATS
		screen.state.stats_filter = {"league": "", "month": "", "team": "", "stat": "goals"}
		screen.refresh()
		await _frames(2)
		await _shot("tap369_stats_360", 4)
		_print_doors("stats", ["statsleague:", "statsmonth:", "statsstat:"])

		LeagueDoors.open_calendar(screen)
		await _frames(2)
		await _shot("tap369_calendar_360", 4)
		_print_doors("calendar", ["day:", "month:"])

		screen.mode = LeagueScreen.MODE_INTEREST
		LeagueSeasonDoors.set_interest(screen, "ENG-MUN1", true)
		screen.state.interest_query = "man"
		screen.refresh()
		await _frames(2)
		await _shot("tap369_interest_360", 4)
		_print_doors("interest", ["interest:add:", "club:", "interest:remove:"])

		screen.mode = LeagueScreen.MODE_WIZARD
		screen.refresh()
		await _frames(2)
		await _shot("tap369_wizard_360", 4)
		_print_doors("wizard", ["wleague:", "mode:"])

		screen.mode = LeagueScreen.MODE_HUB
		screen.refresh()
		await _frames(2)

	func _print_doors(label: String, prefixes: Array) -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var parts: Array = []
		for b in screen.buttons:
			var id := str(b["id"])
			for p in prefixes:
				if id.begins_with(str(p)):
					var rect: Rect2 = b["rect"]
					parts.append("%s=%.0fx%.0f" % [id, rect.size.x, rect.size.y])
					break
		print("TAP %s vp=%s %s" % [label, str(vp), _doors_line(parts)])

	func _doors_line(parts: Array) -> String:
		if parts.size() > 10:
			parts = parts.slice(0, 7) + ["…"] + parts.slice(parts.size() - 3)
		return " ".join(PackedStringArray(parts))

	func _phone() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
		scene._sync_overlay_scale()
		await _frames(2)

	func _short() -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 360.0, 1.0)
		scene._sync_overlay_scale()
		await _frames(2)

	func _desktop() -> void:
		scene.dev.ui_scale = 1.0
		scene._sync_overlay_scale()
		await _frames(2)

class sheet_chrome_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the product-wide sheet chrome (#163): BACK top-left on
	## every sheet, CONTINUE / KICK OFF top-right, the table's two readings in its
	## bottom bar, and BACK on the podium.
	##
	## Boots the real game, builds a generated season, plays two matchdays, and walks
	## every surface the issue names on a desktop window and at handheld scale.
	## Writes a PNG per pose into `res://shots/` and prints each pose's chrome
	## geometry so the evidence page carries numbers as well as pixels.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=sheet_chrome_shots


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

class manager_card_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #1252: the live-sim manager card shows a whole
	## substitution or tactics announcement. Body lines word-wrap to the card's
	## content width, the card grows with the wrapped rows, and it still clears the
	## control bar and the fixture panel.
	##
	## Boots the real game scene, feeds the HUD the same events the match engines
	## raise, and shoots:
	##
	##   * a desktop substitution with a line longer than the old 44-character cut,
	##   * a desktop tactics card whose changes each wrap,
	##   * the same substitution in the phone design space.
	##
	## Writes a PNG per pose into `res://shots/` and prints the card box, the
	## wrapped rows and the control-bar rect it shot.
	## Run it on a display; a headless run has no frame to read back.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=manager_card_shots


	const SUB_TEXT := "Rúben Amorim makes his move — Mason Mount replaces Bruno Fernandes."
	const SUB_MANAGER := "R. Amorim"
	const TACTICS := [

		"Mentality switched from balanced to very attacking",
		"Defensive line pushed up by six metres",
		"Width widened to the touchline",
	]

	func _initialize() -> void:
		boot()
		await _frames(3)
		scene.menus.close()
		scene.hud_layer.visible = true
		scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		await _frames(4)
		if scene.prematch != null and scene.prematch.is_open():
			scene.prematch.screen.click("kick")
			await _frames(2)
		scene.paused = true
		scene.engine.clock = 61.0 * 60.0
		scene.engine.half = 2
		scene.engine.score[0] = 1
		scene.engine.score[1] = 1
		scene.hud.set_hud_visible(true, true)
		await _card(9101, {
			"type": "substitution", "team": 0, "minute": 61, "manager": SUB_MANAGER,
			"text": SUB_TEXT, "window": 1, "at_half_time": false,
		})
		await _shot("issue1252_desktop_substitution", 4)
		_print_card("desktop substitution")
		await _card(9102, {
			"type": "tactics", "team": 0, "minute": 67, "manager": SUB_MANAGER,
			"changes": TACTICS, "formation": "4-3-3", "mentality": "very_attacking",
		})
		await _shot("issue1252_desktop_tactics", 4)
		_print_card("desktop tactics")
		scene.dev.ui_scale = 2.2
		scene._sync_overlay_scale()
		scene.hud.set_hud_visible(true, true)
		await _card(9103, {
			"type": "substitution", "team": 0, "minute": 61, "manager": SUB_MANAGER,
			"text": SUB_TEXT, "window": 1, "at_half_time": false,
		})
		await _shot("issue1252_phone_substitution", 4)
		_print_card("phone substitution")
		scene.hud.manager_card.dismiss()
		print("EXIT touch=", scene.hud.touch, " scale=", scene.hud_scale)
		quit()

	func _card(id: int, ev: Dictionary) -> void:
		var card = scene.hud.manager_card
		card.ev_id = -1
		card.card = {}
		card.hold = 0.0
		var wire: Dictionary = ev.duplicate(true)
		wire["id"] = id
		scene.engine.events.append(wire)
		card.tick(0.1, scene.engine, scene.hud.game)
		scene.hud.queue_redraw()
		await _frames(2)

	func _print_card(label: String) -> void:
		var card = scene.hud.manager_card
		var vp: Vector2 = scene.hud.design_vp()
		var bar: Rect2 = HudControlsPage.rect(vp)
		print("%s: design vp=%s card=%s bar=%s" % [label, vp, card.box, bar])
		print("  clears bar=%s clears fixture=%s" % [
			not card.box.intersects(bar), not card.box.intersects(Rect2(0, 0, 300, 120))])
		var rows: Array = card.wrapped_rows(scene.engine, scene.hud.f_med, vp)
		for i in range(rows.size()):
			print("  row %d: %s" % [i, str(rows[i])])

class android_fix_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the Android touch fixes (#265, #266, #273, #274).
	##
	## Boots the real game scene and shoots, at the phone design space:
	##
	##   * the match bar while a replay view sims — the speed door's caption and the
	##     state line above the bar (#265),
	##   * the fixture picker's header band — the league chips and the heading (#266),
	##   * the New League form after a season left its drawer out (#273),
	##   * the encyclopedia's league table rows (#274).
	##
	## Each pose prints the geometry it shot, so the numbers are checked as well as
	## the pixels. Writes a PNG per pose into `res://shots/`. Run it on a display.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=android_fix_shots


	func _initialize() -> void:
		boot()
		await _frames(3)
		# ---- #265: the simming match bar.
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
		scene.view.set_mode("highlights")
		scene.fast_mode = true
		scene.hud.set_hud_visible(true, true)
		await _phone(1.0)
		scene.hud.queue_redraw()
		await _shot("android265_simming_door", 4)
		_print_door("highlights simming")
		scene.view.set_mode("full")
		scene.fast_mode = false
		scene.speed = 4.0
		scene.hud.queue_redraw()
		await _shot("android265_full_match_door", 4)
		_print_door("full match 4x")
		# ---- #266: the picker's header band. The picker is its own sheet.
		await _desktop()
		scene.open_select(true)
		await _frames(2)
		await _phone(1.0)
		await _shot("android266_picker_header", 4)
		_print_picker()
		await _desktop()
		scene.fixture.close()
		# ---- #273: the New League form, reached from a season whose drawer was out.
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Android Fix Evidence", "generated", "fixture_days", 2026)
		if season != null:
			league.show_season(season)
			await _frames(2)
			await _phone(1.0)
			league.screen.panel.open()
			league.screen.panel.settle()
			league.screen.refresh()
			await _frames(2)
			await _shot("android273_hub_drawer_out", 4)
			print("HUB pose=%s drawer_open=%s" % [str(league.screen.overlay.active_pose),
				str(league.screen.panel.is_open())])
			scene.menus.open_menu()
			await _frames(2)
			_press_menu("new_league")
			await _frames(3)
			await _shot("android273_new_league_form", 4)
			_print_plate()
			league.detach_season()
			league.close()
			await _frames(2)
		# ---- #274: the encyclopedia's league table, on the same phone space.
		scene.menus.close()
		await _frames(2)
		scene.wiki_host.open_page(WikiModel.LEAGUE, "")
		await _frames(3)
		await _shot("android274_wiki_rows", 4)
		_print_wiki()
		scene.wiki_host.close()
		await _frames(2)
		print("EXIT mode=%s touch=%s scale=%.2f" % [scene.mode, str(scene.touch), scene.hud_scale])
		quit()

	## The handset design space: the overlay layer is scaled up, so every sheet lays
	## out in the smaller space a thumb actually sees.
	func _phone(extra_scale: float) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0) * extra_scale
		scene._sync_overlay_scale()
		await _frames(2)

	func _desktop() -> void:
		scene.dev.ui_scale = 1.0
		scene._sync_overlay_scale()
		await _frames(2)

	func _press_menu(id: String) -> void:
		var shell = scene.menus.shell
		var rect: Rect2 = shell.menu.rect_for(id)
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = rect.get_center() * shell.ui_scale
			scene._input(ev)

	func _print_door(label: String) -> void:
		var p := HudPaint.new(scene.hud.chrome, scene.hud.design_vp())
		var door := ""
		var hint := ""
		var door_rect := Rect2()
		var bar := HudControlsPage.rect(p.vp, scene.touch)
		var bw: float = HudControlsPage.width(p.vp, scene.touch)
		var gap: float = HudControlsPage.GAP
		var per: int = HudControlsPage.per_row(p.vp, scene.touch)
		var specs: Array = scene.hud.controls_band.control_specs(p, scene, scene.touch)
		for i in range(specs.size()):
			var r := Rect2(bar.position.x + float(i % per) * (bw + gap),
				bar.position.y + float(i / per) * (HudControlsPage.H + gap), bw, HudControlsPage.H)
			if str(specs[i][0]) == "speed":
				door = str(specs[i][1])
				hint = str(specs[i][2])
				door_rect = r
		var line: String = scene.hud.roster_band.state_label(HudMatchContext.read_scene(scene), scene.hud.controls_band.speed_label(scene))
		print("DOOR %s: door=%s hint='%s' status=%s rect=%s vp=%s" % [label, door, hint, line,
			door_rect, p.vp])

	func _print_picker() -> void:
		var picker = scene.selector
		var vp: Vector2 = picker.design_vp()
		var head: Dictionary = LeagueChromePicker.picker_header(vp)
		var band: Rect2 = LeagueChromePicker.picker_chips_band(vp)
		print("PICKER vp=%s compact=%s heading=%s chips=%s rule_y=%.1f" % [vp, bool(head["compact"]),
			str(head["title"]), band, float(head["rule_y"])])
		var chips := 0
		for b in picker.buttons:
			if str(b["id"]).begins_with("league:"):
				chips += 1
		print("PICKER chips=%d" % chips)

	func _print_plate() -> void:
		var screen = scene.menus.league.screen
		var vp: Vector2 = screen.design_vp()
		var door: Rect2 = screen.panel.tab_rect(vp)
		var covered: Array = []
		for b in screen.buttons:
			if (b["rect"] as Rect2).intersects(door):
				covered.append(str(b["id"]))
		print("PLATE vp=%s mode=%s pose='%s' drawer_open=%s plate=%s answers='%s' controls_under=%s" % [
			vp, screen.mode, str(screen.overlay.active_pose), str(screen.panel.is_open()), door,
			screen.panel.hit(door.get_center(), vp), covered])

	func _print_wiki() -> void:
		var body = scene.wiki_host.screen.body
		var rows: Array = []
		for row in body.rows():
			if str(row["k"]) == "trow":
				rows.append(row["rect"])
		if rows.size() < 2:
			print("WIKI no rows")
			return
		print("WIKI vp=%s rows=%d pitch=%.1f row_h=%.1f touch=%s" % [body.size, rows.size(),
			(rows[1] as Rect2).position.y - (rows[0] as Rect2).position.y,
			(rows[0] as Rect2).size.y, str(body.touch)])
		var r: Rect2 = rows[0]
		var hit: Dictionary = body.hit(Vector2(60.0, r.position.y + r.size.y * 0.5))
		print("WIKI first row answers=%s" % str(hit.get("id", "")))
