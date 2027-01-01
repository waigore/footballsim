extends SceneTree

## Cold-open query ceiling sweep (tier 2, #1457).
##
##   godot --headless --path . --script res://tools/profile/query_ceiling_run.gd \
##     -- --out=.gd-tools/query_ceilings_measured.json
##
## Boots the real main scene headless, builds one fixed-seed season and drives
## every product surface once: all 28 LeagueView modes, all 5 WikiModel pages,
## the AppShell screens, the match entry points and the two overlays. The
## repository, entity-label and entity-search caches are reset immediately
## before each surface so every count is a cold-open count. The profile harness
## scripts are never mounted, so they stay out of the surface set.
##
## Exits 0 only when every expected surface produced a count. The JSON feeds
## tools/lint/lint_query_ceilings.py --measured.


const MAIN_SCENE := "res://scenes/main.tscn"
const SEED := 1457
const DAYS := 4
const WALL_BUDGET_SEC := 300.0
const SHOT_FIXTURES := ["ENG-MUN1", "ENG-MCI1"]

var save_dir := "user://query_ceiling_saves_%d" % OS.get_process_id()
var cache_dir := "user://query_ceiling_cache_%d" % OS.get_process_id()

var game = null
var league: LeagueHost = null
var season: LeagueSeason = null
var screen: LeagueScreen = null

var results := {}
var traces := {}
var out_path := ""
var trace_on := false
var started := 0


func _initialize() -> void:
	started = Time.get_ticks_msec()
	_parse_args()
	_dir(save_dir)
	_dir(cache_dir)
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntityLabel.clear_cache()
	EntitySearch.invalidate()

	game = load(MAIN_SCENE).instantiate()
	root.add_child(game)
	await _sweep_frames(4)
	game.menus.close()

	season = LeagueSeason.create("Ceiling Sweep", "generated", "fixture_days", SEED,
		["PL", "BSA"], true, [], true, true)
	if season == null:
		_fail("the fixed-seed season was not created (%s)" % LeagueSave.last_error)
		return
	for i in range(DAYS):
		season.advance()
	game.menus.league.show_season(season)
	await _sweep_frames(2)
	league = game.menus.league
	screen = league.screen
	screen.set_process(false)
	_seed_vacancy()

	await _sweep_league()
	await _sweep_wiki()
	await _sweep_shell()
	await _sweep_match()
	await _sweep_overlays()

	_sweep_done()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if text.begins_with("--out="):
			out_path = text.substr(6)
		elif text == "--trace":
			trace_on = true
	if out_path == "":
		out_path = ".gd-tools/query_ceilings_measured.json"


func _expected() -> Array:
	var out: Array = []
	for mode in LeaguePose.METADATA.keys():
		out.append("league:%s" % str(mode))
	for page in [WikiModel.LEAGUE, WikiModel.TEAM, WikiModel.PLAYER, WikiModel.MANAGER, WikiModel.CUP]:
		out.append("wiki:%s" % page)
	for shell in ["menu", "settings", "confirm"]:
		out.append("shell:%s" % shell)
	for match in ["fixture-picker", "pre-match", "hud", "goal-replay"]:
		out.append("match:%s" % match)
	out.append("overlay:search")
	out.append("overlay:interest")
	return out


func _sweep_league() -> void:
	var modes: Array = LeaguePose.METADATA.keys()
	modes.sort()
	for mode in modes:
		_prepare_league(str(mode))
		_measure("league:%s" % str(mode), func() -> void:
			screen.mode = str(mode)
			screen.refresh())
		await process_frame


func _prepare_league(mode: String) -> void:
	screen.state.saves = LeagueSaveCatalog.list()
	if mode == LeagueScreen.MODE_LOAD:
		screen.state.load_from = "menu"
	elif mode == LeagueScreen.MODE_REPORT:
		var fixture := _played_fixture()
		screen.state.report = season.report(fixture) if fixture != "" else {}
		screen.state.roundup = []
	elif mode in [LeagueScreen.MODE_CUP, LeagueScreen.MODE_BRACKET,
			LeagueScreen.MODE_CUP_DRAW]:
		screen.state.cup_focus = _first(LeagueCup.active_ids(season.save))
		screen.state.cups_round = ""
	elif mode in [LeagueScreen.MODE_EUROPE, LeagueScreen.MODE_EUROPE_STAGE]:
		var comp := _first(LeagueEurope.active_ids(season.save))
		screen.state.europe = {"comp": comp, "tab": "", "round": ""}
	elif mode == LeagueScreen.MODE_EUROPE_DRAW:
		var comp := _first(LeagueEurope.active_ids(season.save))
		screen.state.europe = {"comp": comp, "tab": "bracket", "round": ""}
		screen.state.europe_draw = {"competition": comp, "round": "", "revealed": 0,
			"done": false, "t": 0.0}
	elif mode in [LeagueScreen.MODE_CONMEBOL, LeagueScreen.MODE_CONMEBOL_STAGE]:
		var comp := _first(LeagueConmebol.active_ids(season.save))
		screen.state.europe = {"comp": comp, "tab": "", "round": ""}
	elif mode == LeagueScreen.MODE_DEAL:
		screen.deal_id = _market_id("deal_id")
	elif mode == LeagueScreen.MODE_WAR:
		screen.war_id = _market_id("war_id")
	elif mode == LeagueScreen.MODE_JOB:
		screen.job_id = _job_id()
	elif mode == LeagueScreen.MODE_JOB_PICK:
		screen.job_pick_club = _job_club()
	elif mode == LeagueScreen.MODE_NEWS_ARTICLE:
		screen.state.news_article_id = _news_article_id()


func _news_article_id() -> int:
	if season == null or season.save == null or not season.save.ensure_open():
		return 0
	var row := PLDatabase.row("SELECT id FROM news_article ORDER BY date DESC, id DESC LIMIT 1;")
	return int(row.get("id", 0)) if not row.is_empty() else 0


func _sweep_wiki() -> void:
	var team := str(TeamData.team_ids()[0])
	var player := str((PLRepository.shared().squad(team)[0] as Dictionary).get("id", ""))
	var manager := str((PLRepository.shared().club(team) as Dictionary).get("manager_id", ""))
	if manager == "":
		var people: Array = JobPeople.all_managers()
		manager = str((people[0] as Dictionary).get("manager_id", "")) if not people.is_empty() else ""
	var pages := [
		[WikiModel.LEAGUE, ""],
		[WikiModel.TEAM, team],
		[WikiModel.PLAYER, player],
		[WikiModel.MANAGER, manager],
		[WikiModel.CUP, _first(LeagueCup.active_ids(season.save))],
	]
	for page in pages:
		_measure("wiki:%s" % str(page[0]), func() -> void:
			game.wiki_host.open_page(str(page[0]), str(page[1])))
		game.wiki_host.close()
		await process_frame


func _sweep_shell() -> void:
	_measure("shell:menu", func() -> void: game.menus.open_menu())
	_measure("shell:settings", func() -> void: game.menus.open_settings())
	_measure("shell:confirm", func() -> void: game.menus.ask_quit())
	game.menus.close()
	await process_frame


func _sweep_match() -> void:
	_measure("match:fixture-picker", func() -> void: game.open_select(true))
	game.fixture.close()
	_measure("match:pre-match", func() -> void: game._on_fixture_confirmed(SHOT_FIXTURES[0],
		SHOT_FIXTURES[1]))
	game.prematch.close()
	_measure("match:hud", func() -> void: game.hud.set_hud_visible(true, true))
	var clip := _clip()
	_measure("match:goal-replay", func() -> void:
		game.replay = GoalReplay.open(game, clip))
	if game.replay != null:
		game.replay.finish(false)
		game.replay = null
	await process_frame


func _sweep_overlays() -> void:
	_measure("overlay:search", func() -> void:
		screen.search.state.query = "manchester"
		screen.search.state.changed())
	screen.search.state.blur()
	_measure("overlay:interest", func() -> void:
		screen.interest.open(InterestNames.CLUB, SHOT_FIXTURES[0], Vector2(100.0, 100.0)))
	screen.interest.close()
	await process_frame


func _measure(surface: String, drive: Callable) -> void:
	_cold()
	QueryMeter.reset()
	QueryMeter.trace_enabled = trace_on
	drive.call()
	results[surface] = QueryMeter.measured(surface)
	traces[surface] = _trace_counts() if trace_on else {}
	QueryMeter.reset()


func _cold() -> void:
	PLRepository.shared().invalidate()
	EntityLabel.clear_cache()
	EntitySearch.invalidate()


func _trace_counts() -> Dictionary:
	var out := {}
	for sql in QueryMeter.trace():
		var key := _normalize(str(sql))
		out[key] = int(out.get(key, 0)) + 1
	return out


func _normalize(sql: String) -> String:
	var text := sql.strip_edges().replace("\n", " ").replace("\t", " ")
	while text.find("  ") >= 0:
		text = text.replace("  ", " ")
	return text.substr(0, 80)


func _sweep_done() -> void:
	var expected := _expected()
	var missing: Array = []
	for surface in expected:
		if not results.has(surface):
			missing.append(str(surface))
	if not missing.is_empty():
		_fail("the sweep skipped %d surface(s): %s" % [missing.size(), ", ".join(
			PackedStringArray(missing))])
		return
	var doc := {"surfaces": results, "traces": traces}
	var out := FileAccess.open(out_path, FileAccess.WRITE)
	if out == null:
		_fail("cannot write %s" % out_path)
		return
	out.store_string(JSON.stringify(doc, "  ", true) + "\n")
	out.close()
	var wall := float(Time.get_ticks_msec() - started) / 1000.0
	print("SWEEP OK surfaces=%d wall=%.1fs out=%s" % [results.size(), wall, out_path])
	_sweep_teardown()
	quit(0)


func _fail(reason: String) -> void:
	printerr("SWEEP FAIL " + reason)
	_sweep_teardown()
	quit(1)


func _sweep_teardown() -> void:
	if season != null:
		season.close()
		season = null
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	for folder in [save_dir, cache_dir]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))


func _sweep_frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _first(rows: Array) -> String:
	return str(rows[0]) if not rows.is_empty() else ""


func _seed_vacancy() -> void:
	if season == null or season.save == null or season.save.actives.is_empty():
		return
	var ids := TeamData.team_ids(str(season.save.actives[0]))
	if ids.is_empty():
		return
	JobAppoint.sack(season.save, str(ids[0]), season.save.current_date(), "performance")


func _played_fixture() -> String:
	for row in season.record.fixtures.all():
		if str(row.get("status", "")) == "played":
			return str(row.get("id", ""))
	return ""


func _clip() -> Dictionary:
	for row in season.record.fixtures.all():
		var fixture := str(row.get("id", ""))
		var clips: Array = season.record.clips.list(fixture)
		if not clips.is_empty():
			return clips[0]
	return {}


func _market_id(key: String) -> String:
	for row in MarketNews.feed(season.save.season_index(), 200):
		var found := str((row as Dictionary).get(key, ""))
		if found != "":
			return found
	return ""


func _job_id() -> String:
	var vacant: Array = JobSeat.all_vacant()
	if vacant.is_empty():
		return ""
	return str(JobView.episode_for(str((vacant[0] as Dictionary).get("club_id", ""))))


func _job_club() -> String:
	var vacant: Array = JobSeat.all_vacant()
	return str((vacant[0] as Dictionary).get("club_id", "")) if not vacant.is_empty() else ""


func _dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
