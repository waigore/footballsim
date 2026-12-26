class_name LeagueWatch
extends RefCounted


const BUDGET_USEC := 30000
const BUILD_TICKS := 15
const BUILD_SLICE_USEC := 50000

var host = null
var port: HudPort = null
var match_port: MatchPort = null

var engine = null

var briefing: Dictionary = {}
var narrative: Dictionary = {}
var match_rules: Dictionary = {}

var building = null
var build_fixture := ""
var build_index := -1

func _init(owner) -> void:
	host = owner
	port = HudPort.new(owner.game)
	match_port = MatchPort.new(owner.game)

func settling() -> bool:
	return engine != null


func leave() -> bool:
	if host == null:
		return false
	var season: LeagueSeason = host.season
	if engine != null or season == null or season.watching_fixture == "":
		return false
	if not port.alive() or match_port.engine() == null:
		return false
	engine = match_port.engine()
	season.finishing = true
	var handler: Callable = match_port.on_engine_event()
	if handler.is_valid() and engine.event_fired.is_connected(handler):
		engine.event_fired.disconnect(handler)
	host._activate()
	if host.screen != null:
		host.screen.pages.open_season(season)
	return true


func resume() -> bool:
	if host == null:
		return false
	var season: LeagueSeason = host.season
	if engine == null or season == null or not season.finishing:
		return false
	engine = null
	season.finishing = false
	_set_narrative({})
	if host.layer != null:
		host.layer.visible = false
	if host.screen != null:
		host.screen.focus.blur()
	host.port.set_paused(false)
	host.port.set_select_visible(false)
	host.port.set_hud_visible(true)
	return true


func tick() -> void:
	if host == null:
		return
	if building != null:
		_step_build()
		return
	var season: LeagueSeason = host.season
	if engine == null:
		return
	if season == null or not season.finishing:


		engine = null
		return
	if not engine.run_to_full_time(BUDGET_USEC):
		return
	var done = engine
	engine = null
	if not match_port.result_recorded():
		match_port.set_result_recorded(LeagueSettle.record_match(done))
	season.record_engine(done)


func clear() -> void:
	engine = null
	briefing = {}
	match_rules = {}
	_set_narrative({})
	abort_build()


func on_match_requested(home: String, away: String, fixture_id: String) -> void:
	briefing = {"home": home, "away": away, "fixture": fixture_id}
	var season: LeagueSeason = host.season
	var fx: Dictionary = season.record.fixtures.one(fixture_id) if season != null else {}
	var competition_id := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var tie_index := LeagueTieStore.tie_index_of(fixture_id)
	var level := LeagueTieStore.aggregate_level(competition_id, stage, tie_index)
	match_rules = MatchBenchRules.for_fixture(competition_id, stage,
		int(fx.get("leg", 1)), level, {}, fx)
	if port.game != null and "match_rules" in port.game:
		port.game.match_rules = match_rules.duplicate(true)

	MatchBilling.bind_scene(port.game, home, fx)
	var prematch = match_port.prematch()
	if prematch != null:
		var req := PreMatchModel.build(home, away, fx, season)
		_set_narrative(req.get("narrative", {}))
		prematch.ask(req, Callable(self, "kick_briefing"),
			Callable(self, "back_from_briefing"), Callable(self, "skip_briefing"))
		return
	_set_narrative({})
	start_watch(home, away)


func kick_briefing() -> void:
	start_watch(str(briefing.get("home", "")), str(briefing.get("away", "")))


func back_from_briefing() -> void:
	_set_narrative({})
	if host.season != null:
		host.season.cancel_watch()
	briefing = {}
	if host.layer != null:
		host.layer.visible = true
	if host.screen != null and host.screen.pages != null:
		host.screen.pages.land_hub()
	port.set_paused(true)


func skip_briefing() -> void:
	_set_narrative({})
	var fixture_id := str(briefing.get("fixture", ""))
	briefing = {}
	if host.season != null:
		LeagueSeasonWatch.settle_as_auto(host.season, fixture_id)
	if host.layer != null:
		host.layer.visible = true
	if host.screen != null and host.screen.pages != null:
		host.screen.pages.land_hub()
	port.set_paused(true)

func start_watch(home: String, away: String) -> void:
	briefing = {}
	if host.layer != null:
		host.layer.visible = false

	if host.screen != null:
		host.screen.focus.blur()
	if host.result != null:
		host.result.clear()
	match_port.set_teams(home, away)
	match_port.set_match_started(true)
	match_port.new_match()
	if port.game != null and "engine" in port.game and port.game.engine != null:
		var decider := str(match_rules.get("decider", ""))
		port.game.engine.requires_winner = decider != ""
		port.game.engine.extra_time_allowed = decider == "extra_time"
		port.game.engine.narrator = CommentaryContext.narrator(narrative)
	port.set_paused(false)
	port.set_hud_visible(true)


func on_goal_highlight(fixture_id: String, goal_index: int) -> void:
	if host.season == null or fixture_id == "" or building != null:
		return
	var clips = host.season.record.clips if host.season.record != null else null
	if clips == null:
		return
	if LeagueHighlights.cached(clips, fixture_id, goal_index):
		_play_goal(fixture_id, goal_index)
		return
	building = LeagueHighlights.begin_build(clips, fixture_id, goal_index)
	if building == null:
		_play_goal(fixture_id, goal_index)
		return
	build_fixture = fixture_id
	build_index = goal_index
	if host.screen != null:
		host.screen.clip_loading = true
		host.screen.refresh()


func _step_build() -> void:
	if host == null or host.screen == null or host.screen.mode != host.screen.MODE_REPORT:
		abort_build()
		return
	var started := Time.get_ticks_usec()
	while true:
		if float(Time.get_ticks_usec() - started) >= BUILD_SLICE_USEC:
			return
		if building.advance(BUILD_TICKS):
			break
	var build = building
	var fixture := build_fixture
	var index := build_index
	building = null
	build_fixture = ""
	build_index = -1
	if host.screen != null:
		host.screen.clip_loading = false
	if host.season != null and host.season.record != null:
		LeagueHighlights.finish_build(host.season.record.clips, fixture, index, build)
	if host.screen != null:
		host.screen.refresh()
	_play_goal(fixture, index)


func abort_build() -> void:
	if building == null:
		return
	building = null
	build_fixture = ""
	build_index = -1
	if host != null and host.screen != null:
		host.screen.clip_loading = false
		host.screen.refresh()


func _play_goal(fixture_id: String, goal_index: int) -> void:
	var pack: Dictionary = host.season.goal_clip(fixture_id, goal_index)
	if pack.is_empty():
		return
	if host.layer != null:
		host.layer.visible = false
	port.set_hud_visible(true)
	match_port.play_goal_clip(pack, on_goal_clip_done)

func on_goal_clip_done() -> void:
	if host == null or not port.alive() or host.screen == null:
		return
	port.set_paused(true)
	port.set_hud_visible(false)
	if host.layer != null:
		host.layer.visible = true
	host.screen.refresh()


func _set_narrative(ctx: Dictionary) -> void:
	narrative = ctx
	if host == null or host.game == null:
		return
	var game = host.game
	if "narrative_context" in game:
		game.narrative_context = ctx
	if "billing" in game and game.billing is MatchBilling:
		(game.billing as MatchBilling).set_meta(&"narrative", ctx)
