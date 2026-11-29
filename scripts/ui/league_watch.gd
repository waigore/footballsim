class_name LeagueWatch
extends RefCounted


const BUDGET_USEC := 30000

var host = null
var port: HostPort = null
var match_port: MatchPort = null

var engine = null

var briefing: Dictionary = {}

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


func on_match_requested(home: String, away: String, fixture_id: String) -> void:
	briefing = {"home": home, "away": away, "fixture": fixture_id}
	var season: LeagueSeason = host.season
	var fx: Dictionary = season.record.fixtures.one(fixture_id) if season != null else {}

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
	_apply_fixture_bench_rules()
	match_port.new_match()
	_apply_requires_winner()
	port.set_paused(false)
	port.set_hud_visible(true)


func _apply_fixture_bench_rules() -> void:
	var fx := _watched_fixture()
	if fx.is_empty() or not port.alive():
		return
	if "match_bench_rules" in port.game:
		port.game.match_bench_rules = MatchBenchRules.for_fixture(fx)


func _apply_requires_winner() -> void:
	var eng = match_port.engine()
	if eng == null:
		return
	var fx := _watched_fixture()
	if fx.is_empty():
		return
	var rules: Dictionary = MatchBenchRules.for_fixture(fx)
	eng.requires_winner = bool(rules.get("plays_extra_time", false))


func _watched_fixture() -> Dictionary:
	var season: LeagueSeason = host.season if host != null else null
	if season == null or season.watching_fixture == "" or season.record == null:
		return {}
	return season.record.fixtures.one(season.watching_fixture)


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
