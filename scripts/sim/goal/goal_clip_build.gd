class_name GoalClipBuild
extends RefCounted

const FPS := 12
const TICK_PER_SAMPLE := 5
const TOTAL_TICKS := 600
const LEAD := 11.0
const PENALTY_TICK := 180
const GUARD_TICK := 440
const TAIL_TICKS := 90

var engine = null
var request: Dictionary = {}
var sides: Dictionary = {}
var seed_value := 0

var home := ""
var away := ""
var team := 0
var penalty := false
var own_goal := false

var cast: GoalClipStage = null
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
	own_goal = bool(req.get("own_goal", false))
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
	cast = GoalClipStage.new()
	cast.begin(engine, team, req, penalty)
	cast.scatter()
	cast.open_intent(LEAD)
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
	var intent = cast.intent
	return {"keys": keys, "frames": frames, "goal": _goal_block(),
		"intent": intent.block() if intent != null else _penalty_block(),
		"engine_seed": seed_value}


func _tick_once() -> void:
	tick_count += 1
	cast.pin_striker()
	if penalty:
		if not shot:
			cast.hold_penalty()
		if not shot and tick_count >= PENALTY_TICK:
			shot = true
			cast.penalty_kick()
	elif tick_count == GUARD_TICK and goal_tick < 0:
		cast.guard_finish()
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


func _sample() -> void:
	var flat: Array = []
	for p in engine.players:
		flat.append(snappedf(p.pos.x, 0.01))
		flat.append(snappedf(p.pos.y, 0.01))
	var scored: bool = goal_tick >= 0 and tick_count >= goal_tick
	if scored and goal_frame < 0:
		goal_frame = frames.size()
	var ref = engine.referee
	var place: Dictionary = engine.ball_placement()
	var shown: Vector2 = place.get("pos", engine.ball.pos)
	frames.append({
		"t": snappedf(float(tick_count) / 60.0, 0.01),
		"c": snappedf(engine.clock, 0.01),
		"s": [int(engine.score[0]), int(engine.score[1])],
		"g": 1 if scored else 0,
		"b":
		[
			snappedf(shown.x, 0.01),
			snappedf(shown.y, 0.01),
			snappedf(float(place.get("z", engine.ball.z)), 0.01),
			snappedf(clampf(float(place.get("alpha", 1.0)), 0.0, 1.0), 0.01)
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
		"scorer_key": str(cast.scorer.key) if cast.scorer != null else "",
		"scorer": str(scored.get("scorer", "")),
		"assist_key": str(scored.get("assist_key", "")),
		"assist": str(scored.get("assist", "")),
		"team": int(scored.get("team", team)),
		"minute": minute,
		"clock": float(event.get("clock", engine.clock)),
		"penalty": penalty,
		"own_goal": own_goal,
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
