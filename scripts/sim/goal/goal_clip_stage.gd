class_name GoalClipStage
extends RefCounted

const PITCH_W := 68.0
const PITCH_L := 105.0

var engine = null
var team := 0
var penalty := false
var scorer = null
var assister = null
var intent = null


func begin(clip_engine: MatchEngine, clip_team: int, req: Dictionary, clip_penalty: bool) -> void:
	engine = clip_engine
	team = clip_team
	penalty = clip_penalty
	scorer = find_player(str(req.get("scorer_id", "")))
	if scorer == null:
		scorer = fallback_scorer()
	assister = find_player(str(req.get("assist_id", "")))
	if assister != null and scorer != null and assister.id == scorer.id:
		assister = null
	if penalty:
		assister = null


func find_player(key: String):
	if key == "":
		return null
	for p in engine.players:
		if str(p.key) == key:
			return p
	return null


func fallback_scorer():
	for p in engine.players:
		if p.team == team and not p.is_gk:
			return p
	return null


func direction() -> int:
	return engine.attacking_dir(team)


func goal_x() -> float:
	return engine.target_goal_pos(team).x


func scatter() -> void:
	var facing := direction()
	var goal := goal_x()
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


func open_intent(lead: float) -> void:
	intent = null
	if penalty or scorer == null:
		return
	intent = GoalIntent.new(engine, team, assister, scorer, lead)
	engine.brain.on_ball.intent = intent


func hold_penalty() -> void:
	if scorer == null:
		return
	engine.phase = "play"
	engine.restart = {}
	engine.restart_timer = 0.0
	var goal: Vector2 = engine.target_goal_pos(team)
	var spot: Vector2 = goal - Vector2(float(direction()) * 11.0, 0.0)
	scorer.pos = spot
	scorer.vel = Vector2.ZERO
	scorer.facing = Vector2(direction(), 0)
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


func penalty_kick() -> void:
	if scorer == null:
		return
	hold_penalty()
	engine.shoot_ball(scorer, 0.0, 0.7, 1.0, "penalty", true)


func guard_finish() -> void:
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
	scorer.pos = goal - Vector2(float(direction()) * 12.0, 0.0)
	scorer.facing = Vector2(direction(), 0)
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


func pin_striker() -> void:
	if penalty or intent == null or scorer == null:
		return
	if engine.ball.owner_id == scorer.id:
		return
	var goal: Vector2 = engine.target_goal_pos(team)
	var spot: Vector2 = goal - Vector2(float(direction()) * 13.0, 0.0)
	scorer.run_until = engine.clock + 5.0
	scorer.run_to = spot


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
