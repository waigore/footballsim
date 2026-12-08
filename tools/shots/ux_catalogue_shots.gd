extends "res://tools/shots/harness.gd"

## UX VLM catalogue captures: one 1600x900 PNG per catalogue screen id under
## `shots/ux_vlm/<id>.png`. Pass `--screens=id,id` to shoot a subset (PR gate);
## omit it to shoot the full catalogue (tier-2).
##
##   xvfb-run -a --server-args="-screen 0 1920x1080x24" \
##     godot --path . --resolution 1600x900 \
##       --script res://tools/shots/ux_catalogue_shots.gd -- --screens=new-league,league-hub

const SEED := 3370
const OUT_DIR := "res://shots/ux_vlm"

var league: LeagueHost = null
var want: Dictionary = {}

func _initialize() -> void:
	_parse_want()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	boot()
	await _frames(3)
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
	await _maybe("fixture-picker", _picker)
	await _maybe("pre-match", _pre_match)
	await _maybe("match-hud", _match_hud)
	await _maybe("match-hud-hidden", _match_hud_hidden)
	await _season_block()
	await _maybe("encyclopedia", _wiki)
	print("EXIT density=%s window=%s want=%d" % [
		str(root.oversampling_override), str(DisplayServer.window_get_size()), want.size()])
	quit()

func _parse_want() -> void:
	want.clear()
	for arg in OS.get_cmdline_user_args():
		if not str(arg).begins_with("--screens="):
			continue
		var raw := str(arg).substr(10).strip_edges()
		if raw == "" or raw == "*":
			return
		for token in raw.split(","):
			var id := str(token).strip_edges()
			if id != "":
				want[id] = true
		return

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

func _season_block() -> void:
	var need_season := false
	for id in [
		"league-hub", "league-table", "league-calendar", "new-league", "load-league",
		"match-report", "league-podium", "league-system", "league-stats",
		"league-interest", "league-europe", "league-conmebol", "league-cups",
		"league-transfers", "league-jobs", "league-news",
	]:
		if _needed(id):
			need_season = true
			break
	if not need_season:
		return
	if scene.prematch != null and scene.prematch.is_open():
		scene.prematch.close()
	await _maybe("new-league", _new_league)
	var comps: Array = ["PL"]
	var want_conmebol := _needed("league-conmebol")
	if want_conmebol:
		comps = ["PL", "BSA"]
	var season := LeagueSeason.create("Catalogue Season", "generated", "fixture_days", SEED,
		comps, false, [], true, want_conmebol)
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
	await _maybe("league-stats", func() -> void:
		LeaguePanelDoors.nav(league.screen, "stats")
		await _catalogue_shot("league-stats"))
	await _maybe("league-interest", func() -> void:
		LeaguePanelDoors.nav(league.screen, "interest")
		await _catalogue_shot("league-interest"))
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
	await _maybe("league-jobs", func() -> void:
		LeaguePanelDoors.nav(league.screen, "jobs")
		var pick_club := ""
		if league.screen.season != null:
			var club := str(TeamData.team_ids(str(league.screen.season.save.actives[0]))[0])
			JobAppoint.sack(league.screen.season.save, club,
				league.screen.season.save.current_date(), "performance")
			pick_club = club
			league.screen.refresh()
		await _catalogue_shot("league-jobs")
		if pick_club != "":
			LeagueJobDoors.press(league.screen, "jpick:%s" % pick_club)
			await _catalogue_shot("league-jobs-pick"))
	await _maybe("league-news", func() -> void:
		LeagueDoors.go(league.screen, LeagueScreen.MODE_NEWS)
		league.screen.refresh()
		await _catalogue_shot("league-news"))
	league.close()
	await _frames(2)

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
	scene.wiki_host.close()
	await _frames(2)

func _catalogue_shot(screen_id: String) -> void:
	if not _needed(screen_id):
		return
	_freeze_match_pose()
	_freeze_backdrop()
	scene.view.sync_type_density()
	await _frames(5)
	_freeze_match_pose()
	RenderingServer.force_draw(false)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % screen_id)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % screen_id)
		return
	var path := "%s/%s.png" % [OUT_DIR, screen_id]
	img.save_png(path)
	print("SHOT %-18s %s density=%.2f path=%s" % [
		screen_id, str(img.get_size()), root.oversampling_override, path])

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
