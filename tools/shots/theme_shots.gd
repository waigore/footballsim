extends "res://tools/shots/harness.gd"

## One 1600x900 frame per player-facing surface the shared Theme touches, for
## the ux-vlm gate: the menu shell, settings, the quit confirm, the fixture
## picker, the pre-match briefing, the league hub and table, the encyclopedia
## and the broadcast HUD.
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/theme_shots.gd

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
