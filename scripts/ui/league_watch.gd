class_name LeagueWatch
extends RefCounted


const BUDGET_USEC := 30000

var host = null
var port: HostPort = null
var match_port: MatchPort = null

var engine = null

var briefing: Dictionary = {}
var match_rules: Dictionary = {}

func _init(owner) -> void:
	host = owner
	port = HostPort.new(owner.game)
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


func tick() -> void:
	if host == null:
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
		match_port.set_result_recorded(PLSimStats.record_match(done))


func clear() -> void:
	engine = null
	briefing = {}
	match_rules = {}


func on_match_requested(home: String, away: String, fixture_id: String) -> void:
	briefing = {"home": home, "away": away, "fixture": fixture_id}
	var season: LeagueSeason = host.season
	var fx: Dictionary = season.record.fixtures.one(fixture_id) if season != null else {}
	var competition_id := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var tie_index := LeagueCupTie.tie_index_of(fixture_id)
	var level := LeagueCupTie.aggregate_level(competition_id, stage, tie_index)
	match_rules = MatchBenchRules.for_fixture(competition_id, stage,
		int(fx.get("leg", 1)), level)
	if port.game != null and "match_rules" in port.game:
		port.game.match_rules = match_rules.duplicate(true)

	MatchBilling.bind_scene(port.game, home, fx)
	var prematch = match_port.prematch()
	if prematch != null:
		var req := PreMatchModel.build(home, away, fx, season)
		prematch.ask(req, Callable(self, "kick_briefing"), Callable(self, "back_from_briefing"))
		return
	start_watch(home, away)


func kick_briefing() -> void:
	start_watch(str(briefing.get("home", "")), str(briefing.get("away", "")))


func back_from_briefing() -> void:
	if host.season != null:
		host.season.cancel_watch()
	briefing = {}
	if host.layer != null:
		host.layer.visible = true
	if host.screen != null:
		host.screen.refresh()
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
	port.set_paused(false)
	port.set_hud_visible(true)


func on_goal_highlight(fixture_id: String, goal_index: int) -> void:
	if host.season == null or fixture_id == "":
		return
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
