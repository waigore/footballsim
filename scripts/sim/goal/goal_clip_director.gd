class_name GoalClipDirector
extends RefCounted

const FPS := 12
const TICK_PER_SAMPLE := 5

const TARGET_LENGTH := 10.0
const CROSS_LEAD := 1.5
const CROSS_AT := TARGET_LENGTH - CROSS_LEAD
const PASS_AT := CROSS_AT - 2.0
const STRIKE_AT := CROSS_AT - 1.1

const TOTAL_TICKS := 600
const GOAL_LINE := 105.0
const PITCH_W := 68.0

var engine = null
var request: Dictionary = {}
var sides: Dictionary = {}
var seed_value := 0

var home := ""
var away := ""
var team := 0
var penalty := false

var scorer = null
var assister = null
var carrier = null

var keys: Array = []
var frames: Array = []

var pass_tick := 0
var strike_tick := 0
var goal_tick := -1
var goal_frame := -1

var tick_count := 0
var done := false


static func play(req: Dictionary, side_arrays: Dictionary, clip_seed: int) -> Dictionary:
	var director := GoalClipDirector.new()
	director.begin(req, side_arrays, clip_seed)
	while not director.advance(120):
		pass
	return director.result()


func begin(req: Dictionary, side_arrays: Dictionary, clip_seed: int) -> void:
	request = req
	sides = side_arrays
	seed_value = clip_seed
	home = str(req.get("home", ""))
	away = str(req.get("away", ""))
	team = 0 if str(req.get("club_id", home)) == home else 1
	penalty = bool(req.get("penalty", false))
	pass_tick = int(round(PASS_AT * 60.0))
	strike_tick = int(round(STRIKE_AT * 60.0))
	engine = MatchEngine.new(seed_value, home, away, Callable(), {}, sides, true)
	engine.record_trails = false
	engine.verbose = false
	var after: Array = req.get("score_after", [0, 0])
	var before := [int(after[0]), int(after[1])]
	before[team] = maxi(int(before[team]) - 1, 0)
	engine.score = before.duplicate()
	engine.teams[0]["score"] = int(before[0])
	engine.teams[1]["score"] = int(before[1])
	var minute := int(req.get("minute", 1))
	var cross_clock := float(minute) * 60.0 - 0.5
	engine.clock = cross_clock - CROSS_AT
	engine.half = 1 if engine.clock < 2700.0 else 2
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	engine.possession_team = team
	engine.possession_loose = false
	scorer = _find(str(req.get("scorer_id", "")))
	if scorer == null:
		scorer = _fallback_scorer()
	assister = _find(str(req.get("assist_id", "")))
	if assister != null and assister.id == scorer.id:
		assister = null
	carrier = assister if assister != null else scorer
	_place_players()
	_begin_possession()
	keys.clear()
	for p in engine.players:
		keys.append(str(p.key))
	_sample()


func advance(max_ticks: int) -> bool:
	if done:
		return true
	var stop := tick_count + maxi(max_ticks, 1)
	while tick_count < TOTAL_TICKS and tick_count < stop:
		_tick_once()
		if done:
			break
	return done


func result() -> Dictionary:
	return {"keys": keys, "frames": frames, "goal": goal_block(), "engine_seed": seed_value}


func goal_block() -> Dictionary:
	var event: Dictionary = {}
	for e in engine.events:
		if str((e as Dictionary).get("type", "")) == "goal":
			event = e
	var scored: Dictionary = engine.last_goal
	var minute := int(scored.get("minute", _request_minute()))
	return {
		"scorer_key": str(scorer.key) if scorer != null else "",
		"scorer": str(scored.get("scorer", "")),
		"assist_key": str(scored.get("assist_key", "")),
		"assist": str(scored.get("assist", "")),
		"team": int(scored.get("team", team)),
		"minute": minute,
		"clock": float(event.get("clock", engine.clock)),
		"penalty": penalty,
		"goal_frame": goal_frame,
	}


func _request_minute() -> int:
	return int(request.get("minute", 1))


func _dir() -> int:
	return int(engine.teams[team]["dir"])


func _goal_x() -> float:
	return GOAL_LINE if _dir() == 1 else 0.0


func _find(key: String):
	if key == "":
		return null
	for p in engine.players:
		if str(p.key) == key:
			return p
	return null


func _fallback_scorer():
	for p in engine.players:
		if p.team == team and not p.is_gk:
			return p
	return null


func _place_players() -> void:
	var dir := _dir()
	var goal_x := _goal_x()
	var attacking: Array = []
	var defending: Array = []
	for p in engine.players:
		if p.team == team:
			attacking.append(p)
		else:
			defending.append(p)
	for i in range(attacking.size()):
		var p = attacking[i]
		var y := 10.0 + (float(i) / float(maxi(attacking.size() - 1, 1))) * (PITCH_W - 20.0)
		var depth := 20.0 + float(i % 4) * 6.0
		p.pos = Vector2(goal_x - float(dir) * depth, y)
	for i in range(defending.size()):
		var p = defending[i]
		if p.is_gk:
			continue
		var y := 12.0 + (float(i) / float(maxi(defending.size() - 1, 1))) * (PITCH_W - 24.0)
		var depth := 4.0 + float(i % 4) * 5.0
		p.pos = Vector2(goal_x - float(dir) * depth, y)
	var keeper = engine._gk_of(1 - team)
	if keeper != null:
		keeper.pos = Vector2(goal_x - float(dir) * 1.2, PITCH_W * 0.5)
	for p in engine.players:
		p.vel = Vector2.ZERO
		p.target = p.pos
		p.facing = Vector2(dir if p.team == team else -dir, 0)
	if scorer != null:
		scorer.pos = Vector2(
			goal_x - float(dir) * 20.0,
			clampf(PITCH_W * 0.5 + engine.rng.randf_range(-2.0, 2.0), 10.0, PITCH_W - 10.0)
		)
		scorer.target = Vector2(goal_x - float(dir) * 15.0, scorer.pos.y)
		scorer.facing = Vector2(dir, 0)
	if carrier != null and carrier != scorer:
		carrier.pos = Vector2(
			goal_x - float(dir) * 26.0,
			clampf(PITCH_W * 0.5 + engine.rng.randf_range(-6.0, 6.0), 10.0, PITCH_W - 10.0)
		)
		carrier.target = Vector2(goal_x - float(dir) * 18.0, carrier.pos.y)
		carrier.facing = Vector2(dir, 0)


func _begin_possession() -> void:
	engine.ball.pos = carrier.pos + carrier.facing * 0.45
	engine.ball.vel = Vector2.ZERO
	engine.ball.z = 0.11
	engine.ball.vz = 0.0
	engine.ball.spin = 0.0
	engine.ball.owner_id = carrier.id
	engine.ball.last_touch_id = carrier.id
	engine.ball.last_touch_team = team
	engine.ball.last_kick_id = carrier.id
	engine.ball.assist_id = -1
	engine.ball.assist_time = -10.0
	engine.ball.shot_team = -1
	engine.ball.planned_goal = false
	carrier.has_ball = true
	engine.possession_team = team
	engine.possession_loose = false


func _tick_once() -> void:
	tick_count += 1
	if penalty:
		if tick_count == pass_tick:
			_penalty_setup()
	else:
		if tick_count == pass_tick and assister != null and assister != scorer:
			engine.pass_ball(carrier, scorer.pos, false, scorer)
	if tick_count == strike_tick:
		_strike()
	engine.tick()
	if goal_tick < 0 and engine.phase == "goal":
		goal_tick = tick_count
	if tick_count % TICK_PER_SAMPLE == 0:
		_sample()
	if tick_count >= TOTAL_TICKS:
		done = true


func _penalty_setup() -> void:
	var dir := _dir()
	var goal_x := _goal_x()
	var spot := Vector2(goal_x - float(dir) * 11.0, PITCH_W * 0.5)
	engine._start_restart("penalty", team, spot)
	engine.restart["taker"] = scorer.id
	engine.restart_timer = 999.0
	if scorer != null:
		scorer.pos = spot
		scorer.target = spot
		scorer.facing = Vector2(dir, 0)
	engine.ball.owner_id = -1


func _strike() -> void:
	var dir := _dir()
	var goal_x := _goal_x()
	var distance := 11.0 if penalty else 16.0
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	scorer.pos = Vector2(
		goal_x - float(dir) * distance,
		clampf(PITCH_W * 0.5 + engine.rng.randf_range(-1.5, 1.5), 22.0, PITCH_W - 22.0)
	)
	scorer.target = scorer.pos
	scorer.facing = Vector2(dir, 0)
	engine.ball.owner_id = scorer.id
	engine.ball.pos = scorer.pos + scorer.facing * 0.45
	engine.ball.vel = Vector2.ZERO
	engine.ball.z = 0.11
	engine.ball.vz = 0.0
	engine.ball.spin = 0.0
	engine.ball.last_touch_id = scorer.id
	engine.ball.last_touch_team = team
	engine.ball.last_kick_id = scorer.id
	if assister != null:
		engine.ball.assist_id = assister.id
		engine.ball.assist_time = engine.clock - 1.0
	engine.shoot_ball(scorer, 0.0, 0.7, 1.0, "penalty" if penalty else "shot", true)


func _sample() -> void:
	var flat: Array = []
	for p in engine.players:
		flat.append(snappedf(p.pos.x, 0.01))
		flat.append(snappedf(p.pos.y, 0.01))
	var scored: bool = goal_tick >= 0 and tick_count >= goal_tick
	if scored and goal_frame < 0:
		goal_frame = frames.size()
	var ref = engine.referee
	var frame := {
		"t": snappedf(float(tick_count) / 60.0, 0.01),
		"c": snappedf(engine.clock, 0.01),
		"s": [int(engine.score[0]), int(engine.score[1])],
		"g": 1 if scored else 0,
		"b":
		[
			snappedf(engine.ball.pos.x, 0.01),
			snappedf(engine.ball.pos.y, 0.01),
			snappedf(engine.ball.z, 0.01)
		],
		"p": flat,
		"r":
		[
			snappedf(ref.pos.x, 0.01),
			snappedf(ref.pos.y, 0.01),
			snappedf(ref.facing.x, 0.01),
			snappedf(ref.facing.y, 0.01)
		],
	}
	frames.append(frame)
