class_name GoalClipBuild
extends RefCounted

const FPS := 12
const TICK_PER_SAMPLE := 5
const TOTAL_TICKS := 600
const LEAD := 11.0
const PENALTY_TICK := 180
const GUARD_TICK := 440
const TAIL_TICKS := 90

const PITCH_W := 68.0
const PITCH_L := 105.0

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
var intent = null

var keys: Array = []
var frames: Array = []
var goal_tick := -1
var goal_frame := -1

var tick_count := 0
var done := false
var shot := false


static func play(req: Dictionary, side_arrays: Dictionary, clip_seed: int) -> Dictionary:
	var build := GoalClipBuild.new()
	build.begin(req, side_arrays, clip_seed)
	while not build.advance(120):
		pass
	return build.result()


func begin(req: Dictionary, side_arrays: Dictionary, clip_seed: int) -> void:
	request = req
	sides = side_arrays
	seed_value = clip_seed
	home = str(req.get("home", ""))
	away = str(req.get("away", ""))
	team = 0 if str(req.get("club_id", home)) == home else 1
	penalty = bool(req.get("penalty", false))
	engine = MatchEngine.new(seed_value, home, away, Callable(), {}, sides, true)
	engine.clip_ai = true
	engine.clip_guard = team
	engine.record_trails = false
	engine.verbose = false
	var after: Array = req.get("score_after", [0, 0])
	var before := [int(after[0]), int(after[1])]
	before[team] = maxi(int(before[team]) - 1, 0)
	engine.score = before.duplicate()
	engine.teams[0]["score"] = int(before[0])
	engine.teams[1]["score"] = int(before[1])
	var minute := int(req.get("minute", 1))
	engine.clock = float(maxi(minute, 1)) * 60.0 - (LEAD + 1.0)
	engine.half = 1 if engine.clock < 2700.0 else 2
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	if engine.brain != null:
		engine.brain.kickoff_lock = 0.0
	scorer = _find(str(req.get("scorer_id", "")))
	if scorer == null:
		scorer = _fallback_scorer()
	assister = _find(str(req.get("assist_id", "")))
	if assister != null and scorer != null and assister.id == scorer.id:
		assister = null
	if penalty:
		assister = null
	_scatter()
	_intent()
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
	return {"keys": keys, "frames": frames, "goal": _goal_block(),
		"intent": intent.block() if intent != null else _penalty_block(),
		"engine_seed": seed_value}


func _dir() -> int:
	return engine.attacking_dir(team)


func _goal_x() -> float:
	return engine.target_goal_pos(team).x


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


func _scatter() -> void:
	var facing := _dir()
	var goal := _goal_x()
	var deep: float = 2.0 * engine.rng.randf_range(0.0, 1.0) + 0.10
	var channel: float = engine.rng.randf_range(-2.0, 2.0)
	_place_cast(facing, goal)
	if scorer != null:
		var keep: float = goal - float(facing) * (11.0 if penalty else (18.0 + deep * 3.0))
		var side: float = clampf(PITCH_W * 0.5 + channel * 4.0, 12.0, PITCH_W - 12.0)
		scorer.pos = Vector2(keep, side)
		scorer.vel = Vector2.ZERO
		scorer.facing = Vector2(facing, 0)
		scorer.target = scorer.pos
	if assister != null and assister != scorer:
		var out: float = goal - float(facing) * (38.0 + deep * 4.0)
		var lane: float = clampf(PITCH_W * 0.5 + channel * 8.0, 10.0, PITCH_W - 10.0)
		assister.pos = Vector2(out, lane)
		assister.vel = Vector2.ZERO
		assister.facing = Vector2(facing, 0)
		assister.target = assister.pos
	var carrier = assister if assister != null else scorer
	if carrier == null:
		return
	for p in engine.players:
		p.has_ball = false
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


func _place_cast(facing: int, goal: float) -> void:
	for p in engine.players:
		var rest: Vector2 = engine.to_world(p.team, p.base)
		var y := clampf(rest.y + engine.rng.randf_range(-1.2, 1.2), 3.0, PITCH_W - 3.0)
		var depth: float
		if p.team == team:
			if p.is_gk:
				depth = 72.0
			else:
				var slot := clampf(engine.attacking_x(team, rest) / PITCH_L, 0.0, 1.0)
				depth = lerpf(46.0, 16.0, slot)
			p.pos = Vector2(goal - float(facing) * depth, y)
			p.facing = Vector2(facing, 0)
		else:
			if p.is_gk:
				depth = 1.2
				y = PITCH_W * 0.5
			else:
				var slot := clampf(engine.attacking_x(1 - team, rest) / PITCH_L, 0.0, 1.0)
				depth = lerpf(8.0, 28.0, 1.0 - slot)
			p.pos = Vector2(goal - float(facing) * depth, y)
			p.facing = Vector2(-facing, 0)
		p.vel = Vector2.ZERO
		p.target = p.pos
		p.has_ball = false
		p.cooldown = 0.0
		p.celebrate = 0.0
		p.offside_flag = false
		p.state = "idle"
		p.mark_id = -1


func _intent() -> void:
	if penalty or scorer == null:
		return
	intent = GoalIntent.new(engine, team, assister, scorer, LEAD)
	engine.brain.on_ball.intent = intent


func _tick_once() -> void:
	tick_count += 1
	_pin_striker()
	if penalty:
		if not shot:
			_hold_penalty()
		if not shot and tick_count >= PENALTY_TICK:
			shot = true
			_penalty_kick()
	elif tick_count == GUARD_TICK and goal_tick < 0:
		_guard_finish()
	if goal_tick >= 0 or engine.phase == "goal":
		_freeze_after_goal()
	engine.tick()
	if goal_tick < 0 and engine.phase == "goal":
		goal_tick = tick_count
		_freeze_after_goal()
	if goal_tick >= 0 and engine.phase == "restart":
		done = true
		return
	if tick_count % TICK_PER_SAMPLE == 0:
		_sample()
	if goal_tick >= 0 and tick_count >= goal_tick + TAIL_TICKS:
		done = true
	elif tick_count >= TOTAL_TICKS:
		done = true


func _freeze_after_goal() -> void:
	for p in engine.players:
		if p.celebrate > 0.0:
			continue
		p.target = p.pos
		p.vel = Vector2.ZERO
		p.run_until = 0.0
		p.speed_scale = 1.0
		p.state = "idle"


func _hold_penalty() -> void:
	if scorer == null:
		return
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	var goal: Vector2 = engine.target_goal_pos(team)
	var spot: Vector2 = goal - Vector2(float(_dir()) * 11.0, 0.0)
	scorer.pos = spot
	scorer.vel = Vector2.ZERO
	scorer.facing = Vector2(_dir(), 0)
	scorer.target = spot
	scorer.cooldown = 0.0
	for p in engine.players:
		p.has_ball = false
	engine.ball.owner_id = scorer.id
	engine.ball.pos = spot + scorer.facing * 0.45
	engine.ball.vel = Vector2.ZERO
	engine.ball.z = 0.11
	engine.ball.vz = 0.0
	engine.ball.spin = 0.0
	engine.ball.last_touch_id = scorer.id
	engine.ball.last_touch_team = team
	engine.ball.shot_team = -1
	engine.ball.planned_goal = false
	scorer.has_ball = true
	engine.possession_team = team
	engine.possession_loose = false


func _penalty_kick() -> void:
	if scorer == null:
		return
	_hold_penalty()
	engine.shoot_ball(scorer, 0.0, 0.7, 1.0, "penalty", true)


func _guard_finish() -> void:
	if scorer == null:
		return
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	for q in engine.players:
		q.offside_flag = false
		q.cooldown = 0.0
	engine.offside_active = false
	engine.offside_phase_team = -1
	engine.possession_team = team
	engine.possession_loose = false
	var goal: Vector2 = engine.target_goal_pos(team)
	scorer.pos = goal - Vector2(float(_dir()) * 12.0, 0.0)
	scorer.facing = Vector2(_dir(), 0)
	scorer.target = scorer.pos
	scorer.cooldown = 0.0
	engine.ball.owner_id = scorer.id
	engine.ball.pos = scorer.pos + scorer.facing * 0.45
	engine.ball.vel = Vector2.ZERO
	engine.ball.z = 0.11
	engine.ball.vz = 0.0
	engine.ball.last_touch_id = scorer.id
	engine.ball.last_touch_team = team
	engine.ball.last_kick_id = scorer.id
	if assister != null and assister.id != scorer.id:
		engine.ball.assist_id = assister.id
		engine.ball.assist_time = engine.clock
	if intent != null:
		intent.delivered = true
	engine.shoot_ball(scorer, 0.0, 0.6, 1.0, "shot", true)


func _pin_striker() -> void:
	if penalty or intent == null or scorer == null:
		return
	if engine.ball.owner_id == scorer.id:
		return
	var goal: Vector2 = engine.target_goal_pos(team)
	var spot: Vector2 = goal - Vector2(float(_dir()) * 13.0, 0.0)
	scorer.run_until = engine.clock + 5.0
	scorer.run_to = spot


func _sample() -> void:
	var flat: Array = []
	for p in engine.players:
		flat.append(snappedf(p.pos.x, 0.01))
		flat.append(snappedf(p.pos.y, 0.01))
	var scored: bool = goal_tick >= 0 and tick_count >= goal_tick
	if scored and goal_frame < 0:
		goal_frame = frames.size()
	var ref = engine.referee
	frames.append({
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
	})


func _goal_block() -> Dictionary:
	var event: Dictionary = {}
	for e in engine.events:
		if str((e as Dictionary).get("type", "")) == "goal":
			event = e
	var scored: Dictionary = engine.last_goal
	var minute := int(scored.get("minute", int(request.get("minute", 1))))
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


func _penalty_block() -> Dictionary:
	return {
		"states": ["finish"] if shot else ["deliver"],
		"delivered": true,
		"deadline": 0.0,
		"late": false,
		"escalations": 0,
		"strike_tick": tick_count if shot else -1,
	}
